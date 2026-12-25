import AppKit
import IOKit.pwr_mgt
import CoreAudio

struct Playback: Equatable {
    var playing = Set<String>()
    var video = Set<String>()
    var output = Set<String>()

    static func isPlayback(_ name: String) -> Bool {
        ["playing audio", "playing video", "video wake lock", "audio playback"].contains(name.lowercased())
    }

    static func read(players: [String: String]) -> Self {
        var state = Self()
        var result: Unmanaged<CFDictionary>?
        if IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
           let entries = result?.takeRetainedValue() as? [NSNumber: [[String: Any]]] {
            for (pid, assertions) in entries {
                let names = assertions.compactMap { item -> String? in
                    guard (item["AssertLevel"] as? Int ?? 1) != 0 else { return nil }
                    return (item["AssertName"] as? String)?.lowercased()
                }
                guard names.contains(where: isPlayback), let app = NSRunningApplication(processIdentifier: pid.int32Value),
                   let id = app.bundleIdentifier else { continue }
                for (path, bundle) in players where matches(id, bundle) {
                    state.playing.insert(path)
                    if names.contains("video wake lock") || names.contains("playing video") {
                        state.video.insert(path)
                    }
                }
            }
        }
        if #available(macOS 14.2, *) {
            let ids = outputClients()
            for (path, bundle) in players where ids.contains(where: { matches($0, bundle) }) {
                state.output.insert(path)
            }
        }
        return state
    }

    static func matches(_ id: String, _ bundle: String) -> Bool {
        id == bundle || id.lowercased().hasPrefix(bundle.lowercased() + ".helper")
    }

    @available(macOS 14.2, *)
    private static func outputClients() -> Set<String> {
        func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                       mElement: kAudioObjectPropertyElementMain)
        }
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyProcessObjectList)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &bytes) == noErr, bytes > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var objects = [AudioObjectID](repeating: 0, count: Int(bytes) / stride)
        guard objects.withUnsafeMutableBytes({ buffer in
            AudioObjectGetPropertyData(system, &list, 0, nil, &bytes, buffer.baseAddress!)
        }) == noErr else { return [] }
        var ids = Set<String>()
        var running = address(kAudioProcessPropertyIsRunningOutput)
        var identifier = address(kAudioProcessPropertyBundleID)
        for client in objects.prefix(Int(bytes) / stride) {
            var enabled: UInt32 = 0
            var size = UInt32(MemoryLayout.size(ofValue: enabled))
            guard AudioObjectGetPropertyData(client, &running, 0, nil, &size, &enabled) == noErr, enabled != 0 else { continue }
            var value: Unmanaged<CFString>?
            size = UInt32(MemoryLayout.size(ofValue: value))
            if AudioObjectGetPropertyData(client, &identifier, 0, nil, &size, &value) == noErr,
               let id = value?.takeRetainedValue() {
                ids.insert(id as String)
            }
        }
        return ids
    }
}

@MainActor final class MediaStream {
    private var process: Process?
    private var reader: Task<Void, Never>?
    var running: Bool { process?.isRunning == true }

    func start(artwork: Bool, receive: @escaping @MainActor (MediaInfo?) -> Void) {
        guard process == nil else { return }
        let paths = ["/opt/homebrew/bin/media-control", "/usr/local/bin/media-control"]
        guard let path = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return }
        let child = Process()
        let pipe = Pipe()
        child.executableURL = URL(fileURLWithPath: path)
        child.arguments = ["stream", "--micros", "--no-diff", "--allow-missing-title", "--debounce=100"] + (artwork ? [] : ["--no-artwork"])
        child.standardOutput = pipe
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        do { try child.run() } catch { return }
        process = child
        let input = pipe.fileHandleForReading
        reader = Task { [weak self] in
            let lines = AsyncStream<Data>(bufferingPolicy: .bufferingNewest(1)) { stream in
                DispatchQueue.global(qos: .utility).async {
                    defer { try? input.close(); stream.finish() }
                    var pending = Data()
                    while pending.count < 16_000_000 {
                        let chunk = input.availableData
                        guard !chunk.isEmpty else { return }
                        pending.append(chunk)
                        while let eol = pending.firstIndex(of: 10) {
                            stream.yield(Data(pending[..<eol]))
                            pending.removeSubrange(...eol)
                        }
                    }
                }
            }
            for await line in lines {
                guard !Task.isCancelled, self?.process === child else { return }
                let update = await Task.detached(priority: .userInitiated) {
                    MediaInfo.decode(String(decoding: line, as: UTF8.self))
                }.value
                guard !Task.isCancelled, self?.process === child else { return }
                receive(update)
            }
            if self?.process === child {
                self?.stop()
                receive(nil)
            }
        }
    }

    nonisolated static func seek(_ info: MediaInfo, fraction: Double) -> Bool {
        guard let seconds = info.target(fraction: fraction),
              let path = ["/opt/homebrew/bin/media-control", "/usr/local/bin/media-control"].first(where: FileManager.default.isExecutableFile) else { return false }
        func run(_ args: [String]) -> Data? {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return nil }
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: timeout)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timeout.cancel()
            return process.terminationStatus == 0 ? data : nil
        }
        guard let data = run(["get","--micros","--no-artwork","--allow-missing-title"]),
              let snapshot = MediaInfo.decode("{\"payload\":" + String(decoding: data, as: UTF8.self) + "}"),
              info.agrees(with: snapshot) else { return false }
        return run(["seek", String(seconds)]) != nil
    }

    func stop() {
        reader?.cancel()
        reader = nil
        if let child = process, child.isRunning { child.terminate() }
        process = nil
    }
}

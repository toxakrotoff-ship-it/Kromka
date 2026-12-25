import Foundation

enum CommandRunner {
    static func run(
        _ path: String, _ args: [String], timeout seconds: TimeInterval, environment: [String: String] = [:]
    ) -> Data? {
        let child = Process()
        let pipe = Pipe()
        child.executableURL = URL(fileURLWithPath: path)
        child.arguments = args
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.standardOutput = pipe
        child.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        do { try child.run() } catch { return nil }
        let timeout = DispatchWorkItem { if child.isRunning { child.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: timeout)
        defer { timeout.cancel() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        child.waitUntilExit()
        return child.terminationStatus == 0 ? data : nil
    }
}

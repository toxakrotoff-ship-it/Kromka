import Foundation

struct Quota: Equatable, Identifiable {
    let id: String
    let minutes: Int
    let remaining: Double
    let reset: Date?
    var window: String {
        if minutes == 10080 { return tr("Неделя") }
        if minutes == 1440 { return tr("Сутки") }
        if minutes <= 0 { return tr("Лимит") }
        return minutes % 60 == 0 ? tr("%@ ч", String(minutes / 60)) : tr("%@ мин", String(minutes))
    }
    static func parse(_ result: [String: Any]) -> [Quota] {
        let groups = result["rateLimitsByLimitId"] as? [String: Any]
        guard let source = (groups?["codex"] ?? result["rateLimits"]) as? [String: Any] else { return [] }
        return ["primary", "secondary"].compactMap { key in
            guard let row = source[key] as? [String: Any],
                let used = row["usedPercent"] as? Double, used.isFinite
            else { return nil }
            let time = (row["resetsAt"] as? Double).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
            return Quota(
                id: key, minutes: row["windowDurationMins"] as? Int ?? 0,
                remaining: min(100, max(0, 100 - used)), reset: time)
        }
    }
}

enum QuotaReader {
    static func read() -> [Quota] {
        let paths = [
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "/Applications/Codex.app/Contents/Resources/codex",
        ]
        guard let path = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return [] }
        let child = Process()
        let input = Pipe()
        let output = Pipe()
        child.executableURL = URL(fileURLWithPath: path)
        child.arguments = ["app-server", "--listen", "stdio://"]
        child.currentDirectoryURL = FileManager.default.temporaryDirectory
        child.standardInput = input
        child.standardOutput = output
        child.standardError = FileHandle.nullDevice
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
        child.environment = env
        do { try child.run() } catch { return [] }
        let deadline = DispatchWorkItem { if child.isRunning { child.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: deadline)
        defer {
            deadline.cancel()
            try? input.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
            if child.isRunning { child.terminate() }
        }
        func send(_ request: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: request)
            data.append(10)
            try input.fileHandleForWriting.write(contentsOf: data)
        }
        do {
            try send([
                "method": "initialize", "id": 1,
                "params": ["clientInfo": ["name": "kromka", "title": "Кромка", "version": "2.0"]],
            ])
            var buffer = Data()
            while buffer.count < 1_048_576 {
                let bytes = output.fileHandleForReading.availableData
                if bytes.isEmpty { break }
                buffer.append(bytes)
                while let eol = buffer.firstIndex(of: 10) {
                    let line = buffer[..<eol]
                    buffer.removeSubrange(...eol)
                    guard let row = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                        let id = row["id"] as? Int
                    else { continue }
                    if row["error"] != nil { return [] }
                    if id == 1 {
                        try send(["method": "initialized", "params": [:]])
                        try send(["method": "account/rateLimits/read", "id": 2])
                    } else if id == 2, let result = row["result"] as? [String: Any] {
                        return Quota.parse(result)
                    }
                }
            }
        } catch {}
        return []
    }
}

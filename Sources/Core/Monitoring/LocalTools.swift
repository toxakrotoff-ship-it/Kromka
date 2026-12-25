import AppKit

struct RepoState: Equatable {
    var branch: String
    var changes: Int
    var ahead = 0
    var behind = 0
    var commit = ""
    var changesLabel: String {
        guard changes > 0 else { return tr("Без изменений") }
        if Localization.shared.language == .en {
            return tr(changes == 1 ? "%@ изменение" : "%@ изменений", String(changes))
        }
        let word: String
        switch (changes % 100, changes % 10) {
        case (11...14, _): word = "изменений"
        case (_, 1): word = "изменение"
        case (_, 2...4): word = "изменения"
        default: word = "изменений"
        }
        return "\(changes) \(word)"
    }
    var syncLabel: String? {
        let parts = [
            ahead > 0 ? tr("%@ к отправке", String(ahead)) : nil,
            behind > 0 ? tr("%@ к получению", String(behind)) : nil,
        ].compactMap { $0 }
        return parts.isEmpty ? nil : tr("Коммиты  ·  ") + parts.joined(separator: "  ·  ")
    }
    static func parse(_ text: String, commit: String = "") -> RepoState? {
        var lines = text.split(separator: "\0")[...]
        guard let first = lines.first, first.hasPrefix("## ") else { return nil }
        lines.removeFirst()
        let head = String(first.dropFirst(3))
        let branch = head.components(separatedBy: "...")[0].replacingOccurrences(of: "No commits yet on ", with: "")
        func count(_ word: String) -> Int {
            guard let r = head.range(of: word + " ", options: .backwards) else { return 0 }
            return Int(head[r.upperBound...].prefix(while: \.isNumber)) ?? 0
        }
        var n = 0
        while let row = lines.popFirst() {
            n += 1
            if row.prefix(2).contains(where: { $0 == "R" || $0 == "C" }), !lines.isEmpty { lines.removeFirst() }
        }
        return RepoState(branch: branch, changes: n, ahead: count("ahead"), behind: count("behind"), commit: commit)
    }
}

struct Accessory: Equatable {
    let name: String
    private let levels: [Level]
    private struct Level: Equatable {
        let label: String
        let percent: Int

        init?(key: String, value: Any) {
            let key = key.lowercased()
            guard key.contains("battery"),
                let percent = Int(String(describing: value).filter(\.isNumber)),
                (0...100).contains(percent)
            else { return nil }
            self.percent = percent
            if key.contains("left") {
                label = "Л "
            } else if key.contains("right") {
                label = "П "
            } else if key.contains("case") {
                label = "Кейс "
            } else {
                label = ""
            }
        }
    }
    var primaryCharge: Int? { levels.first?.percent }
    var parts: [String] { levels.map { tr($0.label) + String($0.percent) + "%" } }
    var symbol: String {
        let key = name.lowercased()
        if key.contains("pods") { return "airpodspro" }
        if key.contains("keyboard") || key.contains("клавиатур") { return "keyboard" }
        if key.contains("trackpad") || key.contains("трекпад") { return "rectangle.and.hand.point.up.left" }
        if key.contains("mouse") || key.contains("мыш") || key.contains("m650") { return "computermouse" }
        return "bolt.horizontal.fill"
    }
    static func parse(_ data: Data) -> [Accessory] {
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let groups = top["SPBluetoothDataType"] as? [[String: Any]]
        else { return [] }
        var result = [Accessory]()
        for group in groups {
            let devices = group["device_connected"] as? [[String: [String: Any]]] ?? []
            for pair in devices {
                for (name, info) in pair {
                    let levels = info.sorted { $0.key < $1.key }.compactMap { Level(key: $0.key, value: $0.value) }
                    result.append(Accessory(name: name, levels: levels))
                }
            }
        }
        return result.sorted { $0.name < $1.name }
    }
}

enum LocalTools {
    static func command(_ path: String, _ args: [String]) -> Data? {
        CommandRunner.run(
            path, args, timeout: 9,
            environment: [
                "LC_ALL": "C", "GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0",
            ])
    }
    static func repo(_ path: String) -> RepoState? {
        let args = ["-C", path, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]
        guard
            let data = command(
                "/usr/bin/git", args + ["status", "--porcelain=v1", "-b", "-z", "--ignore-submodules=all"])
        else { return nil }
        let last = command("/usr/bin/git", args + ["log", "-1", "--format=%h  %s"]) ?? Data()
        return RepoState.parse(
            String(decoding: data, as: UTF8.self),
            commit: String(decoding: last.prefix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
    static func validAlias(_ key: String) -> Bool {
        key.range(of: #"^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,99}\z"#, options: .regularExpression) != nil
    }
    static func aliases() -> [String] {
        let directory = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".ssh")
        var config = (try? String(contentsOf: directory.appendingPathComponent("config"), encoding: .utf8)) ?? ""
        let includes = config.split(separator: "\n").filter {
            $0.lowercased().trimmingCharacters(in: .whitespaces).hasPrefix("include ")
        }
        let folder = directory.appendingPathComponent("config.d")
        if includes.contains(where: { $0.contains("config.d/*") }),
            let files = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        {
            for file in files where !file.lastPathComponent.hasSuffix(".bak") {
                if let body = try? String(contentsOf: file, encoding: .utf8) { config += "\n" + body }
            }
        }
        var names = Set<String>()
        for line in config.split(separator: "\n") {
            let words = line.prefix(while: { $0 != "#" }).split(whereSeparator: { $0.isWhitespace || $0 == "=" })
            if words.first?.lowercased() == "host" {
                for key in words.dropFirst().map(String.init) where validAlias(key) { names.insert(key) }
            }
        }
        return names.sorted()
    }
    static func domain(_ input: String) -> String? {
        var host = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.hasPrefix("https://") { host.removeFirst(8) }
        if host.hasSuffix("/") { host.removeLast() }
        guard host.count < 254,
            host.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z"#, options: .regularExpression)
                != nil
        else { return nil }
        return host
    }
    @MainActor static func connect(_ key: String) throws {
        guard validAlias(key), aliases().contains(key) else { throw CocoaError(.fileReadInvalidFileName) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Kromka-" + UUID().uuidString)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let url = dir.appendingPathComponent(key + ".command")
        let script =
            "#!/bin/sh\n/bin/rm -f \"$0\"\n/bin/rmdir \"$(/usr/bin/dirname \"$0\")\"\nexec /usr/bin/ssh -- '\(key)'\n"
        try Data(script.utf8).write(to: url, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        guard NSWorkspace.shared.open(url) else { throw CocoaError(.fileReadUnknown) }
    }
}

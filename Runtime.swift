import AppKit
import Security

struct RepoState: Equatable {
    var branch: String
    var changes: Int
    var ahead = 0
    var behind = 0
    var commit = ""
    var changesLabel: String {
        guard changes > 0 else { return "Без изменений" }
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
        let parts = [ahead > 0 ? "\(ahead) к отправке" : nil,
                     behind > 0 ? "\(behind) к получению" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : "Коммиты  ·  " + parts.joined(separator: "  ·  ")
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
    let parts: [String]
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
              let groups = top["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var result = [Accessory]()
        for group in groups {
            let devices = group["device_connected"] as? [[String: [String: Any]]] ?? []
            for pair in devices {
                for (name,info) in pair {
                    var levels = [String]()
                    for key in info.keys.sorted() where key.lowercased().contains("battery") {
                        let k = key.lowercased()
                        let label = k.contains("left") ? "Л " : k.contains("right") ? "П " : k.contains("case") ? "Кейс " : ""
                        let number = String(describing: info[key] ?? "").filter(\.isNumber)
                        if let value = Int(number), (0...100).contains(value) { levels.append(label + String(value) + "%") }
                    }
                    result.append(Accessory(name: name, parts: levels))
                }
            }
        }
        return result.sorted { $0.name < $1.name }
    }
}

enum LocalTools {
    static func command(_ path: String, _ args: [String]) -> Data? {
        let child = Process(), pipe = Pipe()
        child.executableURL = URL(fileURLWithPath: path)
        child.arguments = args
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.standardOutput = pipe
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"; env["GIT_OPTIONAL_LOCKS"] = "0"; env["GIT_TERMINAL_PROMPT"] = "0"
        child.environment = env
        do { try child.run() } catch { return nil }
        let timeout = DispatchWorkItem { if child.isRunning { child.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 9, execute: timeout)
        defer { timeout.cancel() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        child.waitUntilExit()
        return child.terminationStatus == 0 ? data : nil
    }
    static func repo(_ path: String) -> RepoState? {
        let args = ["-C", path, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]
        guard let data = command("/usr/bin/git", args + ["status", "--porcelain=v1", "-b", "-z","--ignore-submodules=all"]) else { return nil }
        let last = command("/usr/bin/git", args + ["log", "-1", "--format=%h  %s"]) ?? Data()
        return RepoState.parse(String(decoding: data, as: UTF8.self), commit: String(decoding: last.prefix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
    static func validAlias(_ key: String) -> Bool {
        key.range(of: #"^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,99}\z"#, options: .regularExpression) != nil
    }
    static func aliases() -> [String] {
        let directory = URL(fileURLWithPath:NSHomeDirectory()).appendingPathComponent(".ssh")
        var config = (try? String(contentsOf:directory.appendingPathComponent("config"),encoding:.utf8)) ?? ""
        let includes = config.split(separator:"\n").filter { $0.lowercased().trimmingCharacters(in:.whitespaces).hasPrefix("include ") }
        let folder = directory.appendingPathComponent("config.d")
        if includes.contains(where: { $0.contains("config.d/*") }),
           let files = try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles) {
            for file in files where !file.lastPathComponent.hasSuffix(".bak") {
                if let body = try? String(contentsOf:file,encoding:.utf8) { config += "\n" + body }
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
        guard host.count < 254, host.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z"#, options: .regularExpression) != nil else { return nil }
        return host
    }
    @MainActor static func connect(_ key: String) throws {
        guard validAlias(key), aliases().contains(key) else { throw CocoaError(.fileReadInvalidFileName) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Kromka-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let url = dir.appendingPathComponent(key + ".command")
        let script = "#!/bin/sh\n/bin/rm -f \"$0\"\n/bin/rmdir \"$(/usr/bin/dirname \"$0\")\"\nexec /usr/bin/ssh -- '\(key)'\n"
        try Data(script.utf8).write(to: url, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        guard NSWorkspace.shared.open(url) else { throw CocoaError(.fileReadUnknown) }
    }
}

struct SiteStatus {
    let status: Int
    let ms: Int
    let expiry: Date?
    let checked = Date()
    var days: Int? { expiry.map { Int(floor($0.timeIntervalSinceNow / 86400)) } }
    var issue: String? = nil
    var up: Bool { issue == nil && (200..<400).contains(status) }
}
private final class CertificateObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var expiry: Date?
    var end: Date? { lock.withLock { expiry } }
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if let trust = challenge.protectionSpace.serverTrust,
           let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first {
            if #available(macOS 15, *) {
                lock.withLock { expiry = SecCertificateCopyNotValidAfterDate(leaf) as Date? }
            }
        }
        completionHandler(.performDefaultHandling, nil)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
enum SiteProbe {
    static func label(_ key: String) -> String {
        key.hasPrefix("pwa:") ? "PWA · " + key.dropFirst(4) : key
    }
    // HTTPS is implicit. Prefix a site with pwa: to also check its manifest and script.
    static func endpoint(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pwa = value.hasPrefix("pwa:")
        if pwa { value.removeFirst(4) }
        guard !value.isEmpty, value.utf8.count <= 1024, !value.contains(where:\.isWhitespace),
              !value.contains("\\"), !value.contains(where: { $0.isNewline }) else { return nil }
        let explicit = value.contains("://")
        guard let parsed = URLComponents(string:explicit ? value : "https://" + value),
              parsed.scheme?.lowercased() == "https",
              parsed.user == nil, parsed.password == nil, parsed.query == nil, parsed.fragment == nil,
              let host = parsed.host?.lowercased(), !host.isEmpty, parsed.url != nil else { return nil }
        let octets = host.split(separator:".",omittingEmptySubsequences:false)
        let ipv4 = octets.count == 4 && octets.allSatisfy { part in
            guard let byte = UInt8(part) else { return false }
            return String(byte) == part
        }
        guard ipv4 || LocalTools.domain(host) == host else { return nil }
        var key = host
        if let port = parsed.port {
            guard (1...65535).contains(port) else { return nil }
            if port != 443 { key += ":\(port)" }
        }
        let path = parsed.percentEncodedPath
        if path != "/" { key += path }
        if pwa {
            guard !path.contains("//"), !parsed.path.split(separator: "/").contains("..") else { return nil }
            return "pwa:" + key + (key.hasSuffix("/") ? "" : "/")
        }
        return key
    }
    static func address(_ host:String) -> URL? {
        guard let key = endpoint(host) else { return nil }
        let url = "https://" + (key.hasPrefix("pwa:") ? String(key.dropFirst(4)) : key)
        guard var parts = URLComponents(string:url) else { return nil }
        if parts.path.isEmpty { parts.path = "/" }
        return parts.url
    }
    static func asset(in page: String, root: URL) -> URL? {
        let prefix = NSRegularExpression.escapedPattern(for: root.path(percentEncoded: true) + "assets/")
        guard let path = page.range(of: #"(?<=["'])"# + prefix + #"[A-Za-z0-9_.-]+\.js(?=["'])"#, options: .regularExpression),
              var parts = URLComponents(url: root, resolvingAgainstBaseURL: false) else { return nil }
        parts.percentEncodedPath = String(page[path])
        return parts.url
    }
    private static func verifyPWA(_ session:URLSession, at root:URL) async -> (Int,String?) {
        var code = 0
        do {
            let (html,response) = try await session.data(from:root)
            code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200, let page = String(data:html,encoding:.utf8),
                  page.contains("manifest.webmanifest"),
                  let script = asset(in: page, root: root) else { return (code,"Нет страницы PWA") }
            let (bytes,meta) = try await session.data(from:root.appendingPathComponent("manifest.webmanifest"))
            guard (meta as? HTTPURLResponse)?.statusCode == 200,
                  let manifest = try? JSONSerialization.jsonObject(with:bytes) as? [String:Any],
                  manifest["start_url"] as? String == root.path(percentEncoded: true) else { return (code,"Сбой манифеста") }
            var request = URLRequest(url:script)
            request.httpMethod = "HEAD"
            let (_,js) = try await session.data(for:request)
            guard (js as? HTTPURLResponse)?.statusCode == 200, js.mimeType?.contains("javascript") == true else { return (code,"Сбой JS") }
            return (code,nil)
        } catch { return (code,"Ошибка сети PWA") }
    }
    static func check(_ host: String) async -> SiteStatus {
        let observer = CertificateObserver()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config, delegate: observer, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let start = ProcessInfo.processInfo.systemUptime
        var code = 0
        if host.hasPrefix("pwa:"), let url = address(host) {
            let (status, issue) = await verifyPWA(session,at:url)
            return SiteStatus(status:status,ms:Int((ProcessInfo.processInfo.systemUptime-start)*1000),expiry:observer.end,issue:issue)
        }
        if let url = address(host) {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            if let (_, response) = try? await session.data(for: request) { code = (response as? HTTPURLResponse)?.statusCode ?? 0 }
            if [405,501].contains(code) {
                request.httpMethod = "GET"
                request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
                if let (_, response) = try? await session.bytes(for: request) { code = (response as? HTTPURLResponse)?.statusCode ?? code }
                session.invalidateAndCancel()
            }
        }
        return SiteStatus(status: code, ms: Int((ProcessInfo.processInfo.systemUptime - start)*1000), expiry: observer.end)
    }
}

import Network

struct SSHHealth: Equatable {
    var reachable: Bool
    var ms: Int
    var checked = Date()
}

enum ServerProbe {
    static func check(_ alias: String) async -> SSHHealth? {
        guard LocalTools.validAlias(alias), LocalTools.aliases().contains(alias),
              let data = LocalTools.command("/usr/bin/ssh",["-G", "--", alias]) else { return nil }
        var config = [String:String]()
        for line in String(decoding:data,as:UTF8.self).split(separator:"\n") {
            let pair = line.split(separator:" ",maxSplits:1)
            if pair.count == 2 { config[String(pair[0])] = String(pair[1]) }
        }
        guard let host = config["hostname"], let number = config["port"].flatMap(UInt16.init),
              let port = NWEndpoint.Port(rawValue:number), config["proxycommand"] == nil, config["proxyjump"] == nil else { return nil }
        // Only check whether the configured port accepts a connection. Never authenticate.
        return await withCheckedContinuation { resume in
            let connection = NWConnection(host:NWEndpoint.Host(host),port:port,using:.tcp)
            let queue = DispatchQueue(label:"local.krotov.Kromka.reachability")
            let start = ProcessInfo.processInfo.systemUptime
            let finish: @Sendable (Bool) -> Void = { up in
                guard connection.stateUpdateHandler != nil else { return }
                connection.stateUpdateHandler = nil
                connection.cancel()
                let duration = Int((ProcessInfo.processInfo.systemUptime - start)*1000)
                resume.resume(returning:SSHHealth(reachable:up,ms:duration))
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(true)
                case .failed, .cancelled: finish(false)
                default: break
                }
            }
            queue.asyncAfter(deadline:.now()+5) { finish(false) }
            connection.start(queue:queue)
        }
    }
}

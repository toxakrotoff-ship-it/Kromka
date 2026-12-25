import Foundation
import Security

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
    func urlSession(
        _ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if let trust = challenge.protectionSpace.serverTrust,
            let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
        {
            if #available(macOS 15, *) {
                lock.withLock { expiry = SecCertificateCopyNotValidAfterDate(leaf) as Date? }
            }
        }
        completionHandler(.performDefaultHandling, nil)
    }
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) { completionHandler(nil) }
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
        guard !value.isEmpty, value.utf8.count <= 1024, !value.contains(where: \.isWhitespace),
            !value.contains("\\"), !value.contains(where: { $0.isNewline })
        else { return nil }
        let explicit = value.contains("://")
        guard let parsed = URLComponents(string: explicit ? value : "https://" + value),
            parsed.scheme?.lowercased() == "https",
            parsed.user == nil, parsed.password == nil, parsed.query == nil, parsed.fragment == nil,
            let host = parsed.host?.lowercased(), !host.isEmpty, parsed.url != nil
        else { return nil }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        let ipv4 =
            octets.count == 4
            && octets.allSatisfy { part in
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
    static func address(_ host: String) -> URL? {
        guard let key = endpoint(host) else { return nil }
        let url = "https://" + (key.hasPrefix("pwa:") ? String(key.dropFirst(4)) : key)
        guard var parts = URLComponents(string: url) else { return nil }
        if parts.path.isEmpty { parts.path = "/" }
        return parts.url
    }
    static func asset(in page: String, root: URL) -> URL? {
        let prefix = NSRegularExpression.escapedPattern(for: root.path(percentEncoded: true) + "assets/")
        guard
            let path = page.range(
                of: #"(?<=["'])"# + prefix + #"[A-Za-z0-9_.-]+\.js(?=["'])"#, options: .regularExpression),
            var parts = URLComponents(url: root, resolvingAgainstBaseURL: false)
        else { return nil }
        parts.percentEncodedPath = String(page[path])
        return parts.url
    }
    private static func verifyPWA(_ session: URLSession, at root: URL) async -> (Int, String?) {
        var code = 0
        do {
            let (html, response) = try await session.data(from: root)
            code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200, let page = String(data: html, encoding: .utf8),
                page.contains("manifest.webmanifest"),
                let script = asset(in: page, root: root)
            else { return (code, "Нет страницы PWA") }
            let (bytes, meta) = try await session.data(from: root.appendingPathComponent("manifest.webmanifest"))
            guard (meta as? HTTPURLResponse)?.statusCode == 200,
                let manifest = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                manifest["start_url"] as? String == root.path(percentEncoded: true)
            else { return (code, "Сбой манифеста") }
            var request = URLRequest(url: script)
            request.httpMethod = "HEAD"
            let (_, js) = try await session.data(for: request)
            guard (js as? HTTPURLResponse)?.statusCode == 200, js.mimeType?.contains("javascript") == true else {
                return (code, "Сбой JS")
            }
            return (code, nil)
        } catch { return (code, "Ошибка сети PWA") }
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
            let (status, issue) = await verifyPWA(session, at: url)
            return SiteStatus(
                status: status, ms: Int((ProcessInfo.processInfo.systemUptime - start) * 1000), expiry: observer.end,
                issue: issue)
        }
        if let url = address(host) {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            if let (_, response) = try? await session.data(for: request) {
                code = (response as? HTTPURLResponse)?.statusCode ?? 0
            }
            if [405, 501].contains(code) {
                request.httpMethod = "GET"
                request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
                if let (_, response) = try? await session.bytes(for: request) {
                    code = (response as? HTTPURLResponse)?.statusCode ?? code
                }
                session.invalidateAndCancel()
            }
        }
        return SiteStatus(
            status: code, ms: Int((ProcessInfo.processInfo.systemUptime - start) * 1000), expiry: observer.end)
    }
}

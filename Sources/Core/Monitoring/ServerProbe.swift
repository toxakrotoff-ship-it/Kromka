import Foundation
import Network

struct SSHHealth: Equatable {
    var reachable: Bool
    var ms: Int
    var checked = Date()
}

enum ServerProbe {
    static func check(_ alias: String) async -> SSHHealth? {
        guard LocalTools.validAlias(alias), LocalTools.aliases().contains(alias),
            let data = LocalTools.command("/usr/bin/ssh", ["-G", "--", alias])
        else { return nil }
        var config = [String: String]()
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let pair = line.split(separator: " ", maxSplits: 1)
            if pair.count == 2 { config[String(pair[0])] = String(pair[1]) }
        }
        guard let host = config["hostname"], let number = config["port"].flatMap(UInt16.init),
            let port = NWEndpoint.Port(rawValue: number), config["proxycommand"] == nil, config["proxyjump"] == nil
        else { return nil }
        // Only check whether the configured port accepts a connection. Never authenticate.
        return await withCheckedContinuation { resume in
            let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
            let queue = DispatchQueue(label: "local.krotov.Kromka.reachability")
            let start = ProcessInfo.processInfo.systemUptime
            let finish: @Sendable (Bool) -> Void = { up in
                guard connection.stateUpdateHandler != nil else { return }
                connection.stateUpdateHandler = nil
                connection.cancel()
                let duration = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
                resume.resume(returning: SSHHealth(reachable: up, ms: duration))
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(true)
                case .failed, .cancelled: finish(false)
                default: break
                }
            }
            queue.asyncAfter(deadline: .now() + 5) { finish(false) }
            connection.start(queue: queue)
        }
    }
}

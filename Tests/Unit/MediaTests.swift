import Foundation

extension Tests {
    static func testPlayback() {
        let line =
            #"{"payload":{"bundleIdentifier":"net.imput.helium","title":"Demo","playing":true,"timestampEpochMicros":100000000,"durationMicros":3810621000,"elapsedTimeMicros":20000000,"playbackRate":1.5}}"#
        let item = MediaInfo.decode(line)!
        let example = line.replacingOccurrences(
            of: #""playing":true"#, with: #""playing":true,"supportedCommands":[{"id":24,"enabled":true}]"#)
        let seekable = MediaInfo.decode(example)!
        let another = MediaInfo.decode(example.replacingOccurrences(of: "Demo", with: "Other"))!
        precondition(!seekable.agrees(with: another) && !seekable.agrees(with: item) && seekable.agrees(with: seekable))
        precondition(item.target(fraction: 0.5) == nil)
        precondition(seekable.target(fraction: 0.5) == 1905.3105)
        precondition(seekable.target(fraction: -2) == 0 && seekable.target(fraction: 1.5) == item.duration)
        precondition(seekable.target(fraction: .nan) == nil)
        let now = Date(timeIntervalSince1970: 110)
        precondition(item.elapsed(at: now) == 35)
        precondition(item.elapsed(at: Date(timeIntervalSince1970: 9999)) == item.duration)
        precondition(MediaInfo.clock(item.duration!) == "1:03:30")
        let paused = MediaInfo.decode(line.replacingOccurrences(of: "true", with: "false"))!
        precondition(paused.elapsed(at: now) == 20)
        let seek = MediaInfo.decode(line.replacingOccurrences(of: "20000000", with: "3000000"))!
        precondition(seek.elapsed(at: now) == 18)
        let live = MediaInfo.decode(line.replacingOccurrences(of: "3810621000", with: "0"))!
        precondition(live.duration == nil && live.elapsed(at: now) == 35)
        precondition(MediaInfo.decode(#"{"payload":null}"#) == nil)
        print("PASS 1.5x, pause, seek, hours, live, clear")
    }

    static func testQuotaAndEffects() throws {
        let limit = Quota.parse([
            "rateLimitsByLimitId": [
                "codex": [
                    "primary": ["usedPercent": 30.0, "windowDurationMins": 10080],
                    "secondary": ["usedPercent": 88.0, "windowDurationMins": 300],
                ]
            ]
        ])
        precondition(limit.count == 2 && limit[0].remaining == 70 && limit[1].remaining == 12)
        precondition(Quota.parse(["rateLimits": ["primary": ["usedPercent": NSNull()]]]).isEmpty)
        let savedFX = try JSONDecoder().decode(Effects.self, from: JSONEncoder().encode(Effects()))
        precondition(savedFX == Effects())
        print("PASS two quota windows, no invented values, effects")
    }
}

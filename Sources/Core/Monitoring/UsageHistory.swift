import Foundation

struct UsageHistory {
    static let duration: TimeInterval = 60
    static let interval: TimeInterval = 2
    struct Reading {
        let time: TimeInterval
        let cpu: Double
        let ram: Double
    }
    private(set) var readings: [Reading] = []
    mutating func append(time: TimeInterval, cpu: Double, ram: Double) {
        if let last = readings.last {
            let gap = time - last.time
            if gap > 3 * Self.interval || gap < 0 { readings.removeAll() } else if gap < Self.interval { return }
        }
        readings.removeAll { time - $0.time > Self.duration }
        readings.append(Reading(time: time, cpu: min(100, max(0, cpu)), ram: max(0, ram)))
    }
}

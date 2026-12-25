import Foundation

@main struct Tests {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()
    static let midnight = Date(timeIntervalSince1970: 7)

    static func main() throws {
        try testLocalization()
        try testContext()
        testOutages()
        testLocalTools()
        testUsageHistory()
        try testPreferences()
        testMediaControl()
        testTaskEntry()
        try testClock()
        try testReminders()
        try testQuickTask()
        try testShelf()
        try testBoard()
        testLayout()
        testEdge()
        testPlayback()
        try testQuotaAndEffects()
    }
}

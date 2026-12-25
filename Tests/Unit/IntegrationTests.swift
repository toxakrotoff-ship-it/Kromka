import Foundation

extension Tests {
    static func testPreferences() throws {
        let name = "Kromka.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("invalid".utf8), forKey: Appearance.key)
        precondition(Appearance.load(defaults) == Appearance())
        var appearance = Appearance()
        appearance.clock.face = .dot
        appearance.save(defaults)
        precondition(Appearance.load(defaults) == appearance)
        var board = Board()
        board.order = [.git, .git]
        defaults.set(try JSONEncoder().encode(board), forKey: Board.key)
        let restored = Board.load(defaults)
        precondition(restored.order.first == .git && restored.order.count == Board().order.count)
        precondition(Set(restored.order) == Set(Board().order))
        print("PASS settings round trip, malformed JSON fallback, legacy board order")
    }

    static func testMediaControl() {
        let arm = "/opt/homebrew/bin/media-control"
        let intel = "/usr/local/bin/media-control"
        precondition(MediaControl.executable { _ in false } == nil)
        precondition(MediaControl.executable { $0 == intel } == intel)
        precondition(MediaControl.executable { $0 == arm || $0 == intel } == arm)
        let output = CommandRunner.run(
            "/usr/bin/printenv", ["KROMKA_TEST"], timeout: 3, environment: ["KROMKA_TEST": "ok"])
        precondition(output == Data("ok\n".utf8))
        precondition(CommandRunner.run("/usr/bin/false", [], timeout: 3) == nil)
        print("PASS media-control path selection, command environment and nonzero exit")
    }

    static func testTaskEntry() {
        var shelf = Shelf(apps: [], folders: [])
        let empty = shelf.addTask("   ")
        precondition(!empty && shelf.tasks.isEmpty)
        let added = shelf.addTask("Собрать проект завтра в 15:00 за 30 минут #Demo")
        precondition(added && shelf.tasks.count == 1)
        let task = shelf.tasks[0]
        precondition(task.title == "Собрать проект" && task.details.tag == "Demo")
        precondition(task.due?.hasTime == true && task.reminder == .before(30))
        print("PASS task entry, empty draft, tags, deadline and reminder")
    }
}

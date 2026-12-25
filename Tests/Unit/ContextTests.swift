import Foundation

extension Tests {
    static func testContext() throws {
        let now = Date()
        let t = Todo(title: "A", due: .timed(now))
        precondition(NowItem.nextTask([Todo(title: "B"), t], now: now) == t)
        let meeting = NowItem(action: .meeting(nil), title: "", detail: "", symbol: "")
        let task = NowItem(action: .task(t.id), title: "", detail: "", symbol: "")
        precondition(NowItem.pick([task, meeting]) == meeting)
        precondition(NowItem.pick([]) == nil)
        precondition(AgendaRow.meetingURL("https://meet.google.com/x") != nil)
        precondition(AgendaRow.meetingURL("https://meet.google.com.bad.example/x") == nil)
        precondition(AgendaRow.meetingURL("file:///tmp/zoom.us") == nil)
        precondition(!AgendaRow(time: "", title: "", start: now, end: now).imminent(now))
        try projects()
        try transit()
        print("PASS Now priority, dates and meeting links")
    }
}

extension Tests {
    static func projects() throws {
        let folders = ["/work/Demo", "/home/Demo"]
        var w = Workspace()
        w.select(folders[1])
        var shelf = Shelf(apps: [], folders: folders)
        shelf.addTask("Review #Demo")
        precondition(!w.matches(shelf.tasks[0], folders: folders))
        precondition(w.matches(shelf.tasks[0], folders: [folders[1]]))
        shelf.addTask("Fix #Tag", project: folders[1])
        precondition(w.matches(shelf.tasks[0], folders: folders))
        w.select(folders[0])
        precondition(!w.matches(shelf.tasks[0], folders: folders))
        w.select(folders[1])
        precondition(w.recent == folders.reversed())
        shelf.recordIssue("site.example", project: folders[0])
        shelf.recordIssue("site.example", project: folders[0])
        precondition(shelf.tasks.count == 3)
        shelf.tasks[0].complete()
        shelf.recordIssue("site.example", project: nil)
        precondition(shelf.tasks.count == 4)
        let copy = try JSONDecoder().decode(Shelf.self, from: JSONEncoder().encode(shelf))
        precondition(copy == shelf)
        precondition(Project.link("file:///tmp/xyz") == nil && Project.link("https://u:p@example.org") == nil)
        precondition(Project.link("https://example.org/path") != nil)
        let screen = CGRect(x: 200, y: 0, width: 960, height: 700)
        precondition(EdgeTrigger.inZone(CGPoint(x: 1159, y: 350), screen: screen, right: true))
        precondition(!EdgeTrigger.inZone(CGPoint(x: 201, y: 350), screen: screen, right: true))
        var modes = Modes()
        let old = LayoutSnapshot(board: Board(), hidden: [.clipboard], now: false)
        let work = modes.switchTo(.work, current: old)
        precondition(work.hidden.contains(.player))
        let original = modes.switchTo(.custom, current: work)
        precondition(original == old)
        let restored = try JSONDecoder().decode(Modes.self, from: JSONEncoder().encode(modes))
        precondition(restored == modes)
        print("PASS project paths, tags, history, issue deduplication, right edge and profile restore")
    }
    static func transit() throws {
        var tray = Tray()
        precondition(!tray.add(.text("")))
        precondition(tray.add(.text("sample")) && tray.add(.text("sample")) && tray.items.count == 1)
        for n in 1...31 { precondition(tray.add(.text(String(n)))) }
        precondition(!tray.add(.text("overflow")))
        precondition(tray.items.first == .text("31"))
        precondition(tray.add(.text("sample")) && tray.items.count == Tray.capacity)
        precondition(tray.items.first == .text("sample"))
        var blank = Tray()
        precondition(!blank.add(.text("  \n")))
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let files = ["a.txt", "Тест 2.txt"].map { dir.appendingPathComponent($0) }
        for url in files { try Data("Hello".utf8).write(to: url) }
        let zip = dir.appendingPathComponent("Archive.zip")
        try Tray.archive(files, to: zip)
        precondition(CommandRunner.run("/usr/bin/unzip", ["-t", zip.path], timeout: 5) != nil)
        do {
            try Tray.archive(files, to: files[0])
            preconditionFailure("Overwrote source")
        } catch {}
        let source = try Data(contentsOf: files[0])
        precondition(source == Data("Hello".utf8))
        do {
            try Tray.archive(files + files, to: zip)
            preconditionFailure("Duplicate names")
        } catch {}
        let png = Data(
            base64Encoded:
                "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        let jpg = try Parcel.image(png).encode(.jpeg, size: 1600)
        precondition(jpg.starts(with: [255, 216]))
        print("PASS temporary shelf limits, real ZIP, non-overwrite and image conversion")
    }
}

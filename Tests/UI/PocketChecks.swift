import AppKit

extension App {
    func verifyPocketEdge() {
        let screen = NSScreen.main!
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let second = file.deletingLastPathComponent().appendingPathComponent("sample.txt")
        let p = NSPoint(x: screen.frame.minX + 1, y: screen.visibleFrame.maxY - 36)
        func track(_ down: Bool, _ time: Double) -> Bool {
            trackFile(at: p, on: screen, pressed: down, now: time, board: board)
        }
        model.modes.right = false
        board.setString("file:///tmp/ordinary-text", forType: .string)
        precondition(!track(true, 0))
        precondition(!track(false, 0.1))
        board.clearContents()
        precondition(board.writeObjects([file as NSURL, second as NSURL]))
        precondition(!track(false, 0.2))
        precondition(!trackFile(at: p, on: nil, pressed: true, now: 0.3, board: board))
        model.privacy = true
        precondition(!track(true, 0.4))
        model.privacy = false
        precondition(track(true, 0.5))
        precondition(panel.isVisible && model.drawer == .tray && model.waitingForFile && !model.stream.running)
        precondition(model.tray.items.isEmpty)
        precondition(track(false, 0.6) && track(false, 1))
        precondition(!panel.isVisible && model.drawer == nil && model.tray.items.isEmpty)
        precondition(!track(true, 1.1))  // No new drag generation.
        _ = track(false, 1.2)
        board.clearContents()
        precondition(board.writeObjects([file as NSURL, second as NSURL]))
        precondition(track(true, 2))
        precondition(model.dropEdgeFiles(board))
        precondition(Set(model.tray.items) == Set([.file(file), .file(second)]))
        precondition(!track(false, 2.1) && !model.waitingForFile && model.drawer == .tray)
        model.tray = Tray()
        for n in 1..<Tray.capacity { precondition(model.tray.add(.text("Item \(n)"))) }
        let existing = model.tray.items
        precondition(!model.dropEdgeFiles(board) && model.tray.items == existing)
        model.tray = Tray()
        dismiss()
        print("PASS file edge: off-centre, cancellation, stale drag, no monitor, privacy, multiple files")
        board.clearContents()
        board.setString("Pocket sample", forType: .string)
        model.privacy = true
        performShortcut(.paste, pasteboard: board)
        precondition(!panel.isVisible && model.tray.items.isEmpty)
        model.privacy = false
        performShortcut(.pocket)
        precondition(model.drawer == .tray && panel.isVisible)
        performShortcut(.pocket)
        precondition(!panel.isVisible)
        performShortcut(.paste, pasteboard: board)
        precondition(panel.isVisible && model.tray.items == [.text("Pocket sample")])
        performShortcut(.search)
        precondition(model.drawer == .search)
        performShortcut(.panel)
        precondition(!panel.isVisible)
        model.tray = Tray()
        model.updateHotkey = { action, _ in action != .search }
        model.setShortcut(.paste, enabled: true)
        model.setShortcut(.search, enabled: true)
        precondition(model.activeKeys == [.paste] && model.unavailableKeys == [.search])
        model.setShortcut(.paste, enabled: false)
        precondition(model.activeKeys.isEmpty)
        model.unavailableKeys.removeAll()
        print("PASS hotkeys: independent conflicts, open, paste, search, toggle and privacy")
    }
}

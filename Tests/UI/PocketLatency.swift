import AppKit

extension App {
    // Opt-in measurement using the same window, model and private pasteboard for each run.
    func measurePocketDrop() {
        let screen = NSScreen.main!
        let point = CGPoint(x: screen.frame.minX + 1, y: screen.frame.midY)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let files = (0..<16).map { i -> URL in
            let url = root.appendingPathComponent("sample-\(i).txt")
            try! Data("Sample".utf8).write(to: url)
            return url
        }
        let image = URL(fileURLWithPath: CommandLine.arguments[1])
        let cases = [[files[0]], [image], files, [files[1]], [files[2]], [files[3]], [files[4]], [files[5]]]
        @MainActor func run(_ i: Int) {
            guard i < cases.count else {
                try? FileManager.default.removeItem(at: root)
                NSApp.terminate(nil)
                return
            }
            let urls = cases[i]
            let board = NSPasteboard.withUniqueName()
            precondition(board.writeObjects(urls.map { $0 as NSURL }))
            model.tray = Tray()
            precondition(showPocketForFile(on: screen, at: point))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
                precondition(panel.frame.height == PanelLayout.dropHeight)
                let providers = urls.map { NSItemProvider(object: $0 as NSURL) }
                let start = ProcessInfo.processInfo.systemUptime
                let native = i < 5
                precondition(native ? model.dropEdgeFiles(board) : model.receive(providers))
                let callback = ProcessInfo.processInfo.systemUptime - start
                @MainActor func sample() {
                    let elapsed = ProcessInfo.processInfo.systemUptime - start
                    precondition(elapsed < 5, "Pocket failed to present content")
                    if model.tray.items.count == urls.count && panel.frame.height >= 245 && !model.waitingForFile {
                        panel.displayIfNeeded()
                        let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
                        print(
                            "POCKET \(i) \(native ? "edge" : "provider") x\(urls.count) callback_ms=\(Int(callback*1000)) expanded_ms=\(Int(ms))"
                        )
                        fflush(stdout)
                        board.releaseGlobally()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
                            dismiss()
                            run(i + 1)
                        }
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.004) { sample() }
                    }
                }
                DispatchQueue.main.async { sample() }
            }
        }
        run(0)
    }
}

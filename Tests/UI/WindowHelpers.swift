import AppKit

extension App {
    func findScroll(_ view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView, !(scroll.documentView is NSTextView) { return scroll }
        for child in view.subviews {
            if let match = findScroll(child) { return match }
        }
        return nil
    }

    func clickHeader(x: CGFloat = 55, fromTop: CGFloat = 34) {
        postClick(in: panel, x: x, y: panel.frame.height - fromTop, eventNumber: 2)
    }

    func postClick(in window: NSWindow, x: CGFloat, y: CGFloat, eventNumber: Int = 1) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let click = NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: y),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: eventNumber, clickCount: 1, pressure: 1)!
            NSApp.postEvent(click, atStart: false)
        }
    }

    func capture(_ suffix: String? = nil, of target: NSView? = nil) {
        let view = target ?? panel.contentView!
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let filename = CommandLine.arguments[1] + (suffix.map { "." + $0 + ".png" } ?? "")
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: filename))
    }
}

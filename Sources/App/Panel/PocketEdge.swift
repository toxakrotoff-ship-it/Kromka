import SwiftUI

// Cover the gap between the screen edge and the inset panel while dragging.
// Only the AppKit drop callback may consume file URLs, never a hover.
@MainActor final class PocketEdge: NSView {
    private let strip = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var entered: (NSScreen, CGPoint) -> Bool = { _, _ in false }
    var dropped: (NSPasteboard) -> Bool = { _ in false }

    init() {
        super.init(frame: .zero)
        strip.isOpaque = false
        strip.backgroundColor = .white.withAlphaComponent(0.005)
        strip.hasShadow = false
        strip.level = .floating
        strip.hidesOnDeactivate = false
        strip.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        strip.contentView = self
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }
    func arm(_ frame: CGRect) {
        if strip.frame != frame { strip.setFrame(frame, display: false) }
        if !strip.isVisible { strip.orderFrontRegardless() }
    }
    func clear() {
        if strip.isVisible { strip.orderOut(nil) }
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let screen = strip.screen, sender.draggingSourceOperationMask.contains(.copy),
            sender.draggingPasteboard.types?.contains(.fileURL) == true,
            entered(screen, strip.convertPoint(toScreen: sender.draggingLocation))
        else { return [] }
        return .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dropped(sender.draggingPasteboard)
    }
}

// Accept the file URLs in the drop callback, before the drag pasteboard expires.
// The normal dashboard still uses SwiftUI providers for text, links and images.
struct PocketFileTarget: NSViewRepresentable {
    let model: Model
    final class Target: NSView {
        weak var model: Model?
        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            guard model?.waitingForFile == true, model?.allowsPocketDrop == true,
                sender.draggingSourceOperationMask.contains(.copy),
                sender.draggingPasteboard.types?.contains(.fileURL) == true
            else { return [] }
            return .copy
        }
        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            model?.dropEdgeFiles(sender.draggingPasteboard) ?? false
        }
    }
    func makeNSView(context: Context) -> Target {
        let view = Target()
        view.registerForDraggedTypes([.fileURL])
        return view
    }
    func updateNSView(_ view: Target, context: Context) { view.model = model }
}

extension Model {
    var allowsPocketDrop: Bool {
        !privacy && modes.focus == nil && !modal && !editing && settings == nil && scheduling == nil
    }

    func dropEdgeFiles(_ board: NSPasteboard) -> Bool {
        guard allowsPocketDrop, drawer == .tray,
            let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
            !urls.isEmpty
        else { return false }
        var next = tray
        for url in urls {
            guard next.add(.file(url)) else {
                waitingForFile = false
                message = tr("Карман заполнен или объект слишком большой")
                return false
            }
        }
        tray = next
        waitingForFile = false
        return true
    }
}

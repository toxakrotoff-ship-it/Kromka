import AppKit
import SwiftUI

final class EdgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var escape: () -> Void = {}
    var navigate: (Int) -> Void = { _ in }
    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var switched = false
    private var lastScroll: TimeInterval = 0
    private var resizingTo: CGFloat?

    func configure() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override func cancelOperation(_ sender: Any?) { escape() }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53 {
            escape()
            return
        }
        if event.type == .swipe && abs(event.deltaX) > abs(event.deltaY) {
            navigate(event.deltaX < 0 ? 1 : 0)
            return
        }
        if event.type == .scrollWheel && event.hasPreciseScrollingDeltas && event.momentumPhase.isEmpty {
            if event.phase.contains(.began) || event.timestamp - lastScroll > 0.4 {
                horizontal = 0
                vertical = 0
                switched = false
            }
            lastScroll = event.timestamp
            horizontal += event.scrollingDeltaX
            vertical += abs(event.scrollingDeltaY)
            if abs(horizontal) > 1.65 * vertical && abs(horizontal) > 5 {
                if abs(horizontal) > 55 && !switched {
                    switched = true
                    navigate(horizontal < 0 ? 1 : 0)
                }
                return
            }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            let key = event.charactersIgnoringModifiers,
            let action = ["c": "copy:", "v": "paste:", "x": "cut:", "a": "selectAll:", "z": "undo:"][key],
            NSApp.sendAction(NSSelectorFromString(action), to: nil, from: self)
        {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    func fit(content: CGFloat, viewport: CGFloat, model: Model) {
        guard isVisible, !model.waitingForFile, content > 0, viewport > 0, let screen else { return }
        let available = screen.visibleFrame
        var frame = self.frame
        let target = PanelLayout.fitted(
            screen: available.height, current: frame.height, content: content, viewport: viewport)
        guard abs(frame.height - target) > 0.5, resizingTo != target else { return }
        let center = isKeyWindow || model.busy ? frame.maxY - target : round(available.midY - target / 2)
        frame.origin.y = max(available.minY + 10, min(available.maxY - target - 10, center))
        frame.size.height = target
        // The compact file target has no room for a row. Show the list on the first layout pass.
        let expandingDrop = model.drawer == .tray && self.frame.height <= PanelLayout.dropHeight
        if !expandingDrop && model.fx.resize && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            resizingTo = target
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.17
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                DispatchQueue.main.async {
                    if self?.resizingTo == target { self?.resizingTo = nil }
                }
            }
        } else {
            setFrame(frame, display: true)
        }
        invalidateShadow()
    }

    func present(model: Model, on screen: NSScreen, fileY: CGFloat?) {
        let frame = screen.visibleFrame
        let height =
            model.drawer == .tray
            ? min(fileY == nil ? 380 : PanelLayout.dropHeight, frame.height - 20)
            : PanelLayout.height(
                screen: frame.height,
                events: model.connected ? max(1, model.agenda.count) : 0, tasks: model.shelf.tasks.count)
        let origin = NSPoint(
            x: model.modes.right ? screen.frame.maxX - PanelLayout.width - 10 : screen.frame.minX + 10,
            y: max(frame.minY + 10, min(frame.maxY - height - 10, round((fileY ?? frame.midY) - height / 2))))
        let initial = NSRect(origin: origin, size: NSSize(width: PanelLayout.width, height: height))
        if fileY != nil {
            // Supersede any in-flight resize from the previous page before placing the drop target.
            resizingTo = nil
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                self.animator().setFrame(initial, display: false)
            }
        }
        setFrame(initial, display: false)
        if !(contentView is ShelfView) {
            let view = ShelfView(rootView: Dashboard(m: model))
            view.sizingOptions = []
            view.autoresizingMask = [.width, .height]
            contentView = view
        }
        if fileY == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !isVisible {
            if model.fx.spring, let view = contentView {
                view.wantsLayer = true
                let movement = CASpringAnimation(keyPath: "transform.translation.x")
                movement.fromValue = model.modes.right ? 26 : -26
                movement.toValue = 0
                movement.mass = 1
                movement.stiffness = 370
                movement.damping = 28
                movement.duration = movement.settlingDuration
                view.layer?.add(movement, forKey: "appearance")
            }
            alphaValue = 0
            orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 1
            }
        } else {
            alphaValue = 1
            orderFrontRegardless()
        }
        invalidateShadow()
    }
}

private final class ShelfView: NSHostingView<Dashboard> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

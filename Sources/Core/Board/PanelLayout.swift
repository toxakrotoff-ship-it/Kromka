import CoreGraphics
import Foundation

struct EdgeTrigger {
    private var since: TimeInterval?
    private var screen: CGRect?
    private var away: TimeInterval?
    private var blocked = false

    static func fileStrip(screen: CGRect, visible: CGRect, right: Bool) -> CGRect {
        CGRect(x: right ? screen.maxX - 10 : screen.minX, y: visible.minY, width: 10, height: visible.height)
    }

    static func inZone(_ point: CGPoint, screen: CGRect, right: Bool = false) -> Bool {
        screen.contains(point) && (right ? point.x >= screen.maxX - 4 : point.x < screen.minX + 4)
            && abs(point.y - screen.midY) <= min(110, screen.height / 5)
    }

    mutating func opens(_ point: CGPoint, on frame: CGRect?, now: TimeInterval, right: Bool = false) -> Bool {
        guard let frame, Self.inZone(point, screen: frame, right: right) else {
            self = Self()
            return false
        }
        if blocked { return false }
        if screen != frame {
            screen = frame
            since = now
        }
        return now - (since ?? now) >= 0.18
    }

    mutating func closes(_ point: CGPoint, panel: CGRect, busy: Bool, now: TimeInterval) -> Bool {
        if busy || panel.insetBy(dx: -18, dy: -16).contains(point) {
            away = nil
            return false
        }
        if away == nil { away = now }
        return now - (away ?? now) >= 0.48
    }

    mutating func dismissed() {
        self = Self()
        blocked = true
    }
}

struct PanelLayout {
    static let width: CGFloat = 362
    static let dropHeight: CGFloat = 144

    static func height(screen: CGFloat, events: Int, tasks: Int) -> CGFloat {
        let rows = CGFloat(min(events, 3)) * 25 + CGFloat(min(tasks, 2)) * 36
        return min(screen - 20, 576 + rows)
    }

    static func fitted(screen: CGFloat, current: CGFloat, content: CGFloat, viewport: CGFloat) -> CGFloat {
        let chrome = current - viewport
        return min(screen - 20, max(106, ceil(chrome + content + 10)))
    }

    static func thumb(content: CGFloat, viewport: CGFloat, offset: CGFloat) -> CGRect? {
        let overflow = content - viewport
        guard viewport > 0, overflow > 1 else { return nil }
        let length = min(viewport, max(22, min(80, viewport * viewport / content)))
        let position = min(1, max(0, offset / overflow))
        return CGRect(x: 0, y: (viewport - length) * position, width: 2.5, height: length)
    }
}

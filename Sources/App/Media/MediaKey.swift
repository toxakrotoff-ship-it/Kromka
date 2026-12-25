import AppKit
import IOKit.hidsystem

enum MediaKey: CaseIterable {
    case previous, play, next

    var command: String {
        switch self {
        case .previous: return "previous-track"
        case .play: return "toggle-play-pause"
        case .next: return "next-track"
        }
    }

    private var code: Int {
        switch self {
        case .previous: return Int(NX_KEYTYPE_PREVIOUS)
        case .play: return Int(NX_KEYTYPE_PLAY)
        case .next: return Int(NX_KEYTYPE_NEXT)
        }
    }
    func event(down: Bool) -> CGEvent? {
        let flags = (down ? 0xA : 0xB) << 8
        return NSEvent.otherEvent(
            with: .systemDefined, location: .zero,
            modifierFlags: .init(rawValue: UInt(flags)), timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | flags, data2: -1)?.cgEvent
    }
}

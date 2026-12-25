import CoreGraphics
import Foundation

extension Tests {
    static func testBoard() throws {
        var board = Board()
        precondition(Set(board.order) == Set(SectionID.allCases))
        board.move(.web, to: .git)
        board.swapPage(.git)
        board.fold(.web)
        board.sizes[.tasks] = .large
        precondition(board.theme(.sunset, hour: 12) == .sunset)
        precondition(WidgetSize.allCases.map { $0.pick(2, 4, 8) } == [2, 4, 8])
        board.auto = true
        precondition(board.page(0).contains(.git) && board.folded.contains(.web))
        precondition(board.theme(.sunset, hour: 7) == .frost && board.theme(.sunset, hour: 20) == .midnight)
        let savedBoard = try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(board))
        precondition(savedBoard == board)
        print("PASS board layout and settings")
    }

    static func testClock() throws {
        let oldClock =
            #"{"face":"DOT","size":36,"twelve":true,"seconds":true,"dateLook":"Краткая","side":"Слева","ink":"Небо"}"#
        var migrated = try JSONDecoder().decode(ClockStyle.self, from: Data(oldClock.utf8))
        precondition(migrated.face == .dot && migrated.dateStyle == DateOptions() && migrated.dateLook == .short)
        migrated.dateStyle.face = .calendar
        migrated.resetClock()
        precondition(migrated.face == .rounded && migrated.dateStyle.face == .calendar && migrated.side == .left)
        migrated.face = .outline
        migrated.resetDate()
        precondition(migrated.dateStyle == DateOptions() && migrated.face == .outline)
        var look = Appearance()
        precondition(look.clock.time(midnight, calendar: utc).digits == "00:00")
        look.clock.twelve = true
        look.clock.seconds = true
        precondition(look.clock.time(midnight, calendar: utc) == ("12:00:07", "AM"))
        precondition(look.clock.time(midnight.addingTimeInterval(43200), calendar: utc) == ("12:00:07", "PM"))
        precondition(look.clock.time(midnight.addingTimeInterval(82800), calendar: utc) == ("11:00:07", "PM"))
        for section in SectionID.allCases {
            look.panel.toggle(section)
            precondition(!look.panel.shows(section))
        }
        let decoded = try JSONDecoder().decode(Appearance.self, from: JSONEncoder().encode(look))
        precondition(decoded == look)
        for face in ClockFace.allCases {
            look.clock.face = face
            let restored = try JSONDecoder().decode(Appearance.self, from: JSONEncoder().encode(look))
            precondition(restored == look)
        }
        for glyph in "0123456789:DOT" {
            let rows = DotMatrix.rows[glyph]!
            precondition(rows.count == 7 && rows.contains(where: { $0 != 0 }))
            precondition(rows.allSatisfy { Int($0) < (1 << DotMatrix.width(glyph)) })
        }
        precondition(Set("0123456789".map { DotMatrix.rows[$0]! }).count == 10)
        precondition(DotMatrix.columns("00:00") == 25 && DotMatrix.columns("12:59:59") == 39)
        precondition(DotMatrix.columns("9:05") == 19)
        print("PASS all clock faces, DOT digits, column widths and masks")
        look.clock = ClockStyle()
        precondition(look.panel.hidden.count == SectionID.allCases.count)
        print("PASS legacy clock, independent resets, 12h, 24h, noon, midnight, clock reset, widget preferences")
    }

    static func testLayout() {
        precondition(PanelLayout.thumb(content: 390, viewport: 400, offset: 0) == nil)
        let top = PanelLayout.thumb(content: 900, viewport: 400, offset: -30)!
        let end = PanelLayout.thumb(content: 900, viewport: 400, offset: 510)!
        precondition(top.minY == 0 && end.maxY == 400 && top.width <= 3)
        precondition(PanelLayout.height(screen: 650, events: 3, tasks: 15) == 630)
        precondition(PanelLayout.height(screen: 980, events: 2, tasks: 0) == 626)
        precondition(PanelLayout.fitted(screen: 970, current: 630, content: 480, viewport: 460) == 660)
        precondition(PanelLayout.fitted(screen: 800, current: 640, content: 1320, viewport: 470) == 780)
        print("PASS adaptive panel, no overflow, overscroll, indicator bounds")
    }

    static func testEdge() {
        var state = EdgeTrigger()
        let screen = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let p = CGPoint(x: -1440, y: 550)
        let other = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = CGRect(x: -1430, y: 250, width: 320, height: 600)
        let visible = screen.insetBy(dx: 0, dy: 30)
        let left = EdgeTrigger.fileStrip(screen: screen, visible: visible, right: false)
        let right = EdgeTrigger.fileStrip(screen: screen, visible: visible, right: true)
        precondition(left.contains(CGPoint(x: -1440, y: 135)) && !left.contains(CGPoint(x: -1430, y: 135)))
        precondition(!left.contains(CGPoint(x: -1440, y: 115)) && left.maxX == frame.minX)
        precondition(right.contains(CGPoint(x: -1, y: 960)) && !right.contains(p))
        precondition(!EdgeTrigger.inZone(.init(x: -1436, y: 550), screen: screen))
        precondition(!EdgeTrigger.inZone(.init(x: -1440, y: 661), screen: screen))
        precondition(!state.opens(p, on: screen, now: 0))
        precondition(!state.opens(p, on: screen, now: 0.13))
        precondition(!state.opens(.zero, on: other, now: 0.15))
        precondition(!state.opens(p, on: screen, now: 0.2))
        precondition(state.opens(p, on: screen, now: 0.4))
        precondition(!state.closes(p, panel: frame, busy: false, now: 1))
        precondition(!state.closes(.zero, panel: frame, busy: false, now: 2))
        precondition(!state.closes(.zero, panel: frame, busy: true, now: 3))
        precondition(!state.closes(.zero, panel: frame, busy: false, now: 4))
        precondition(state.closes(.zero, panel: frame, busy: false, now: 4.5))
        state.dismissed()
        precondition(!state.opens(p, on: screen, now: 5))
        precondition(!state.opens(p, on: screen, now: 6))
        precondition(!state.opens(.zero, on: nil, now: 7))
        precondition(!state.opens(p, on: screen, now: 8))
        precondition(state.opens(p, on: screen, now: 8.2))
        print("PASS edge, dwell, gap, close, hold, rearm")
    }
}

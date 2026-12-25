import Foundation

enum StyleTab: String, CaseIterable {
    case clock = "Часы"
    case date = "Дата"
    case panel = "Панель"
    case effects = "Эффекты"
}
enum Hue: String, Codable, CaseIterable {
    case white = "Белый"
    case mint = "Мята"
    case sky = "Небо"
    case violet = "Сирень"
    case pink = "Роза"
    case peach = "Персик"
    case gold = "Золото"
}
enum ClockFace: String, Codable, CaseIterable {
    case rounded = "Мягкий"
    case standard = "Системный"
    case mono = "Моно"
    case dot = "DOT"
    case led = "LED"
    case pixel = "Pixel"
    case retro = "Retro Flip"
    case outline = "Outline"
}

enum DotMatrix {
    // Each row holds five bits, left to right. The colon uses just one column.
    static let rows: [Character: [UInt8]] = [
        "0": [14, 17, 17, 17, 17, 17, 14],
        "1": [4, 12, 4, 4, 4, 4, 14],
        "2": [14, 17, 1, 2, 4, 8, 31],
        "3": [30, 1, 1, 14, 1, 1, 30],
        "4": [2, 6, 10, 18, 31, 2, 2],
        "5": [31, 16, 16, 30, 1, 1, 30],
        "6": [6, 8, 16, 30, 17, 17, 14],
        "7": [31, 1, 2, 4, 8, 8, 8],
        "8": [14, 17, 17, 14, 17, 17, 14],
        "9": [14, 17, 17, 15, 1, 2, 12],
        ".": [0, 0, 0, 0, 0, 0, 1],
        ":": [0, 0, 1, 0, 1, 0, 0],
        "D": [30, 17, 17, 17, 17, 17, 30],
        "O": [14, 17, 17, 17, 17, 17, 14],
        "T": [31, 4, 4, 4, 4, 4, 4],
    ]

    static func width(_ character: Character) -> Int { character == ":" || character == "." ? 1 : 5 }
    static func columns(_ text: String) -> Int {
        max(1, text.reduce(0) { $0 + width($1) + 1 } - 1)
    }
}
enum ClockSize: Int, Codable, CaseIterable {
    case small = 24
    case regular = 30
    case large = 36
}
enum DateLook: String, Codable, CaseIterable {
    case full = "Полная"
    case short = "Краткая"
    case digits = "Цифры"
    case hidden = "Нет"
}
enum DateFace: String, Codable, CaseIterable {
    case classic = "Классика"
    case badge = "Акцент"
    case calendar = "Календарь"
    case dot = "DOT"
}
enum DateSize: Int, Codable, CaseIterable {
    case small = 11
    case regular = 13
    case large = 15
}
struct DateOptions: Codable, Equatable {
    var face = DateFace.classic
    var size = DateSize.regular
    var ink = Hue.white
    var match = false
}
enum DateSide: String, Codable, CaseIterable {
    case left = "Слева"
    case right = "Справа"
    case below = "Снизу"
}
enum GlassStyle: String, Codable, CaseIterable {
    case light = "Лёгкое"
    case regular = "Обычное"
    case dense = "Плотное"
}
enum SectionID: String, Codable, CaseIterable {
    case apps, folders, player, calendar, tasks, metrics, limits
    case clipboard, git, ssh, web, devices
    var label: String {
        switch self {
        case .clipboard: return tr("Буфер обмена")
        case .git: return tr("Статус проектов")
        case .ssh: return "SSH"
        case .web: return tr("Сайты")
        case .devices: return tr("Устройства")
        case .apps: return tr("Приложения")
        case .folders: return tr("Проекты")
        case .player: return tr("Плеер")
        case .calendar: return tr("Календарь")
        case .tasks: return tr("Задачи")
        case .metrics: return tr("Нагрузка Mac")
        case .limits: return "Codex / ChatGPT"
        }
    }
    var symbol: String {
        switch self {
        case .clipboard: return "doc.on.clipboard"
        case .git: return "point.3.connected.trianglepath.dotted"
        case .ssh: return "terminal"
        case .web: return "globe"
        case .devices: return "airpodspro"
        case .apps: return "square.grid.2x2"
        case .folders: return "folder"
        case .player: return "play.circle"
        case .calendar: return "calendar"
        case .tasks: return "checklist"
        case .metrics: return "waveform.path.ecg"
        case .limits: return "gauge.with.dots.needle.50percent"
        }
    }
}

struct ClockStyle: Codable, Equatable {
    var twelve = false
    var seconds = false
    var size = ClockSize.regular
    var face = ClockFace.rounded
    var ink = Hue.white
    var dateLook = DateLook.full
    var side = DateSide.right
    var dateOptions: DateOptions?
    var dateStyle: DateOptions {
        get { dateOptions ?? DateOptions() }
        set { dateOptions = newValue }
    }

    mutating func resetClock() {
        self = ClockStyle(dateLook: dateLook, side: side, dateOptions: dateOptions)
    }

    mutating func resetDate() {
        dateLook = .full
        side = .right
        dateOptions = nil
    }

    func time(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> (digits: String, period: String) {
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        let h = c.hour ?? 0
        let hour = twelve ? String(h % 12 == 0 ? 12 : h % 12) : String(format: "%02d", h)
        let tail = seconds ? String(format: ":%02d", c.second ?? 0) : ""
        return (hour + String(format: ":%02d", c.minute ?? 0) + tail, twelve ? (h < 12 ? "AM" : "PM") : "")
    }
}

struct PanelStyle: Codable, Equatable {
    var accent = Hue.mint
    var glass = GlassStyle.regular
    var hidden: Set<SectionID> = []
    func shows(_ section: SectionID) -> Bool { !hidden.contains(section) }
    mutating func toggle(_ section: SectionID) {
        if !hidden.insert(section).inserted { hidden.remove(section) }
    }
}

struct Appearance: Codable, Equatable {
    static let key = "appearance.v1"
    var clock = ClockStyle()
    var panel = PanelStyle()

    static func load(_ defaults: UserDefaults) -> Self {
        defaults.readJSON(Self.self, forKey: key) ?? Self()
    }

    func save(_ defaults: UserDefaults) {
        defaults.writeJSON(self, forKey: Self.key)
    }
}

enum Theme: String, CaseIterable, Codable {
    case graphite = "Graphite"
    case aurora = "Aurora"
    case midnight = "Midnight"
    case frost = "Frost"
    case sunset = "Sunset"
    var accent: Hue {
        switch self {
        case .graphite: return .white
        case .aurora: return .mint
        case .midnight: return .violet
        case .frost: return .sky
        case .sunset: return .peach
        }
    }
}
enum ChartMode: String, CaseIterable, Codable {
    case plot = "Графики"
    case rings = "Кольца"
}

struct Effects: Codable, Equatable {
    static let key = "effects.v1"
    var theme = Theme.aurora
    var radius = 26.0
    var gap = 11.0
    var glow = 0.26
    var shine = true
    var artTint = true
    var cover = true
    var blur = true
    var equalizer = true
    var seek = true
    var marquee = true
    var dissolve = true
    var zoom = true
    var spring = true
    var resize = true
    var complete = true
    var digits = true
    var chart = ChartMode.plot
    var warnings = true
    var hints = true
    var battery = true
    var chargePulse = true
    var wantsArt: Bool { artTint || cover || blur }

    static func load(_ defaults: UserDefaults) -> Effects {
        defaults.readJSON(Self.self, forKey: key) ?? Self()
    }
}

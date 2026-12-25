import Foundation
import Observation

enum AppLanguage: String, CaseIterable {
    case system, ru, en

    static let key = "interfaceLanguage"

    static func load(_ defaults: UserDefaults) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .system
    }

    func resolved(preferred: [String] = Locale.preferredLanguages) -> Self {
        guard self == .system else { return self }
        for identifier in preferred {
            if let code = Locale(identifier: identifier).language.languageCode?.identifier,
                let match = Self(rawValue: code), match != .system
            {
                return match
            }
        }
        return .en
    }

    var title: String {
        switch self {
        case .system: return tr("Как в macOS")
        case .ru: return "Русский"
        case .en: return "English"
        }
    }
}

// Observation also updates nested views that don't receive Model directly.
@Observable final class Localization {
    static let shared = Localization()
    private(set) var language: AppLanguage = .ru
    var locale: Locale { Locale(identifier: language == .ru ? "ru_RU" : "en_GB") }

    private static let english = Bundle.main.resourceURL.flatMap {
        Bundle(url: $0.appendingPathComponent("en.lproj"))
    }

    func select(_ selection: AppLanguage) {
        language = selection.resolved()
    }

    func string(_ key: String) -> String {
        guard language == .en else { return key }
        return Self.english?.localizedString(forKey: key, value: key, table: nil) ?? key
    }
}

func tr(_ key: String, _ arguments: String...) -> String {
    let format = Localization.shared.string(key)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

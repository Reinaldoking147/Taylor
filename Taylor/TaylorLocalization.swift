import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case pt = "pt"
    case en = "en"
    case es = "es"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Sistema (\(resolvedCode.uppercased()))"
        case .pt: return "Português"
        case .en: return "English"
        case .es: return "Español"
        }
    }

    var resolvedCode: String {
        if self != .system { return rawValue }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.hasPrefix("pt") { return "pt" }
        if preferred.hasPrefix("es") { return "es" }
        return "en"
    }

    var aiLanguagePrompt: String {
        switch resolvedCode {
        case "pt": return "Responda sempre em Português."
        case "es": return "Responde siempre en Español."
        default: return "Always respond in English."
        }
    }
}

struct L10n {
    static var lang: String {
        let saved = UserDefaults.standard.string(forKey: "Taylor_AppLanguage") ?? "system"
        return (AppLanguage(rawValue: saved) ?? .system).resolvedCode
    }

    static func t(_ pt: String, _ en: String, _ es: String? = nil) -> String {
        switch lang {
        case "pt": return pt
        case "es": return es ?? en
        default: return en
        }
    }
}

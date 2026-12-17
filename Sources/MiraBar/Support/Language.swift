import Foundation

enum Language {
  static var preference: String {
    get { UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "zh" }
    set { UserDefaults.standard.set(newValue, forKey: "interfaceLanguage") }
  }
  static var chinese: Bool {
    switch preference {
    case "en": return false
    case "zh": return true
    default: return Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
    }
  }
}

func tr(_ zh: String, _ en: String) -> String { Language.chinese ? zh : en }

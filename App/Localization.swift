import Foundation
import Observation

/// 앱 화면 언어. 시스템 언어와 상관없이 설정에서 고른다(기본 한국어).
/// 데이터 파일 이름(받은편지함.md, 예정.md, 설정.md, 할일 폴더)은 언어와 상관없이 그대로다.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case ko
    case en
    case zh = "zh-Hans"
    case ja

    var id: String { rawValue }

    /// 그 언어로 쓴 이름(언어 고르는 목록에 그대로 보여 준다).
    var nativeName: String {
        switch self {
        case .ko: "한국어"
        case .en: "English"
        case .zh: "简体中文"
        case .ja: "日本語"
        }
    }

    var locale: Locale {
        switch self {
        case .ko: Locale(identifier: "ko_KR")
        case .en: Locale(identifier: "en_US")
        case .zh: Locale(identifier: "zh_Hans_CN")
        case .ja: Locale(identifier: "ja_JP")
        }
    }

    /// 요일 이름 등에 쓰는 그레고리력(일요일 시작).
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = locale
        c.firstWeekday = 1
        return c
    }

    static var current: AppLanguage { LanguageStore.shared.language }
}

/// 고른 언어를 기억한다. @Observable이라, 화면이 `L()`을 부르면 언어가 바뀔 때 저절로 다시 그린다.
@Observable
final class LanguageStore: @unchecked Sendable {
    static let shared = LanguageStore()
    private static let key = "appLanguage"

    var language: AppLanguage {
        didSet { if !isTemporary { UserDefaults.standard.set(language.rawValue, forKey: Self.key) } }
    }

    /// 스냅샷용: 저장하지 않고 이번 실행에서만 바꾼다.
    private var isTemporary = false

    func setTemporarily(_ language: AppLanguage) {
        isTemporary = true
        self.language = language
    }

    private init() {
        language = UserDefaults.standard.string(forKey: Self.key).flatMap(AppLanguage.init(rawValue:)) ?? .ko
    }
}

/// 한국어 원문을 키로 고른 언어의 문구를 돌려준다. 번역이 없으면 원문 그대로.
func L(_ korean: String) -> String {
    let language = AppLanguage.current
    guard language != .ko else { return korean }
    return Translations.table[language]?[korean] ?? korean
}

/// 형식 문자열(`%d`, `%@`) 버전.
func L(_ korean: String, _ args: CVarArg...) -> String {
    String(format: L(korean), locale: AppLanguage.current.locale, arguments: args)
}

import Foundation

/// Which country and language YouTube content should lean towards.
/// This is separate from the app's interface language, which follows the iPhone.
enum Region: String, CaseIterable, Identifiable {
    case tw, us, jp, kr

    var id: String { rawValue }

    static var current: Region {
        if let saved = UserDefaults.standard.string(forKey: "region"), let region = Region(rawValue: saved) {
            return region
        }
        switch Locale.current.language.languageCode?.identifier {
        case "ja": return .jp
        case "ko": return .kr
        case "zh": return .tw
        default: return .us
        }
    }

    /// Shown in the picker, each in its own language.
    var name: String {
        switch self {
        case .tw: "台灣（中文）"
        case .us: "United States (English)"
        case .jp: "日本（日本語）"
        case .kr: "대한민국 (한국어)"
        }
    }

    private var language: String {
        switch self {
        case .tw: "zh-TW"
        case .us: "en"
        case .jp: "ja"
        case .kr: "ko"
        }
    }

    /// Adds YouTube's language and country to an address.
    func apply(to url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let ours = ["hl", "gl", "persist_hl", "persist_gl"]
        parts.queryItems = (parts.queryItems ?? []).filter { !ours.contains($0.name) } + [
            URLQueryItem(name: "hl", value: language), URLQueryItem(name: "gl", value: rawValue.uppercased()),
            URLQueryItem(name: "persist_hl", value: "1"), URLQueryItem(name: "persist_gl", value: "1"),
        ]
        return parts.url ?? url
    }

    // Search words, written in the language of the content wanted. Order: tw, us, jp, kr.
    private func pick(_ words: [String]) -> String { words[Region.allCases.firstIndex(of: self)!] }

    var learnChinese: String { pick(["學中文", "learn Chinese", "中国語 勉強", "중국어 공부"]) }
    var learnJapanese: String { pick(["日文學習", "learn Japanese", "日本語 勉強", "일본어 공부"]) }
    var learnEnglish: String { pick(["英文學習", "learn English", "英語 勉強", "영어 공부"]) }
    var learnKorean: String { pick(["韓文學習", "learn Korean", "韓国語 勉強", "한국어 공부"]) }
    var news: String { pick(["今日新聞", "today's news", "今日のニュース", "오늘 뉴스"]) }
    var fitness: String { pick(["居家健身", "home workout", "宅トレ", "홈트레이닝"]) }
    var dubbed: String { pick(["中文版", "English dub", "日本語", "한국어 더빙"]) }
    var cartoons: [String] {
        [pick(["哆啦A夢", "Doraemon", "ドラえもん", "도라에몽"]), pick(["寶可夢", "Pokemon", "ポケモン", "포켓몬"]),
         pick(["戰鬥陀螺", "Beyblade", "ベイブレード", "베이블레이드"]), pick(["膽大黨", "Dandadan", "ダンダダン", "단다단"])]
    }
}

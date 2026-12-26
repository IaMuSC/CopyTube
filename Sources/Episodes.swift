import Foundation

/// A video found on the current page.
struct FoundVideo: Codable, Identifiable {
    let url: URL
    let title: String
    var id: URL { url }
}

enum Episodes {
    /// Body of an async script: scrolls so more results load, collecting videos as JSON text.
    static let script = """
        const seen = new Map();
        const collect = () => {
          for (const a of document.querySelectorAll('a[href*="/watch?v="]')) {
            const title = a.querySelector('h3, h4')?.textContent.trim();
            const id = new URL(a.href, location.href).searchParams.get('v');
            if (title && id && !seen.has(id)) seen.set(id, { url: 'https://m.youtube.com/watch?v=' + id, title });
          }
        };
        for (let i = 0; i < 8; i++) {
          collect();
          window.scrollTo(0, document.documentElement.scrollHeight);
          await new Promise(resolve => setTimeout(resolve, 900));
        }
        collect();
        window.scrollTo(0, 0);
        return JSON.stringify([...seen.values()]);
        """

    /// The episode number written in a title: 第12集, 第十二話, EP12, #12.
    static func number(in title: String) -> Int? {
        let patterns = [#/第\s*([0-9０-９零一二三四五六七八九十百兩]+)\s*[集話话回화회]/#,
                        #/(?i:\bep(?:isode)?)\.?\s*([0-9]+)/#,
                        #/#\s*([0-9]+)/#,
                        #/([0-9]+)\s*[화회]/#]
        for pattern in patterns {
            if let match = title.firstMatch(of: pattern) { return value(String(match.1)) }
        }
        return nil
    }

    private static func value(_ text: String) -> Int? {
        let plain = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        if let number = Int(plain) { return number }
        let digits: [Character: Int] = ["零": 0, "一": 1, "二": 2, "兩": 2, "三": 3, "四": 4,
                                        "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        var total = 0, current = 0
        for character in plain {
            if let digit = digits[character] { current = digit }
            else if character == "十" { total += max(current, 1) * 10; current = 0 }
            else if character == "百" { total += max(current, 1) * 100; current = 0 }
            else { return nil }
        }
        return total + current
    }

    /// Adds videos not seen before, then sorts again.
    static func merged(_ old: [FoundVideo], _ new: [FoundVideo]) -> [FoundVideo] {
        var seen = Set(old.map(\.url))
        return sorted(old + new.filter { seen.insert($0.url).inserted })
    }

    /// Numbered videos first, from episode 1; the rest keep their search order.
    static func sorted(_ videos: [FoundVideo]) -> [FoundVideo] {
        videos.enumerated()
            .sorted { (number(in: $0.element.title) ?? .max, $0.offset) < (number(in: $1.element.title) ?? .max, $1.offset) }
            .map(\.element)
    }
}

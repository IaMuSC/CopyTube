import Foundation

/// YouTube's own subtitles for a video being watched online, with YouTube's translation.
enum Captions {
    private struct Track: Decodable {
        let baseUrl: String
        let languageCode: String
        let kind: String?          // "asr": made by speech recognition
    }

    static let languages = [(code: "zh-Hant", name: "繁體中文"), (code: "en", name: "English"),
                            (code: "ja", name: "日本語"), (code: "ko", name: "한국어")]

    /// What subtitles are translated into: the picked language, else the device's.
    static var language: String {
        get {
            if let picked = UserDefaults.standard.string(forKey: "subtitleLanguage") { return picked }
            let device = Locale.current.language.languageCode?.identifier ?? "zh"
            return device == "zh" ? "zh-Hant" : device
        }
        set { UserDefaults.standard.set(newValue, forKey: "subtitleLanguage") }
    }

    static func load(videoID: String) async -> [Line] {
        guard let tracks = try? await tracks(videoID), !tracks.isEmpty else { return [] }
        // The spoken language is the recognised one; prefer a hand-written track in it.
        let spoken = tracks.first { $0.kind == "asr" }?.languageCode
        let original = tracks.first { $0.kind != "asr" && $0.languageCode == spoken }
            ?? tracks.first { $0.kind == "asr" } ?? tracks[0]
        guard let lines = try? await lines(original.baseUrl) else { return [] }

        let target = language
        guard !original.languageCode.hasPrefix(target.prefix(2)) else { return lines }
        // YouTube's translation often fails the first time, so try up to three times.
        for attempt in 1...3 {
            if let translated = try? await self.lines(original.baseUrl + "&tlang=" + target), !translated.isEmpty {
                return paired(lines, with: translated)
            }
            if attempt < 3 { try? await Task.sleep(for: .seconds(attempt)) }
        }
        return lines
    }

    private static func tracks(_ videoID: String) async throws -> [Track] {
        var request = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The iPhone app's identity: caption addresses given to it work without further tokens.
        request.setValue("com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
                         forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["videoId": videoID, "context": ["client": [
            "clientName": "IOS", "clientVersion": "20.10.4", "deviceModel": "iPhone16,2"]]])
        struct Reply: Decodable {
            struct Captions: Decodable { let playerCaptionsTracklistRenderer: List? }
            struct List: Decodable { let captionTracks: [Track]? }
            let captions: Captions?
        }
        let data = try await URLSession.shared.data(for: request).0
        return try JSONDecoder().decode(Reply.self, from: data).captions?.playerCaptionsTracklistRenderer?.captionTracks ?? []
    }

    private static func lines(_ address: String) async throws -> [Line] {
        guard let url = URL(string: address + "&fmt=json3") else { return [] }
        return parse(try await URLSession.shared.data(from: url).0)
    }

    /// YouTube's "json3" caption format.
    static func parse(_ data: Data) -> [Line] {
        struct File: Decodable {
            struct Event: Decodable {
                struct Segment: Decodable { let utf8: String? }
                let tStartMs: Double?
                let dDurationMs: Double?
                let segs: [Segment]?
            }
            let events: [Event]?
        }
        let events = (try? JSONDecoder().decode(File.self, from: data))?.events ?? []
        let lines = events.compactMap { event -> Line? in
            let text = (event.segs ?? []).compactMap(\.utf8).joined()
                .replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, let start = event.tStartMs else { return nil }
            return Line(start: start / 1000, end: (start + (event.dDurationMs ?? 2000)) / 1000, text: text)
        }
        // Automatic captions stay on screen into the next line; end each where the next begins.
        return lines.indices.map { i in
            let line = lines[i]
            let next = i + 1 < lines.count ? lines[i + 1].start : line.end
            return Line(start: line.start, end: min(line.end, max(next, line.start)), text: line.text)
        }
    }

    static func paired(_ original: [Line], with translated: [Line]) -> [Line] {
        original.map { line in
            var line = line
            // The translation may be cut differently: take the line that shares the most time.
            let shared = { (other: Line) in min(line.end, other.end) - max(line.start, other.start) }
            // It may also put several lines' text on one later line, leaving a hole: show that line early.
            line.translation = translated.filter { shared($0) > 0 }.max { shared($0) < shared($1) }?.text
                ?? translated.first { $0.start >= line.start && $0.start - line.start < 12 }?.text
            return line
        }
    }
}

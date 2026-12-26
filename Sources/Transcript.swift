import AVFoundation
import NaturalLanguage
import Speech

/// One subtitle line.
struct Line: Codable, Identifiable {
    var id = UUID()
    let start: Double
    let end: Double
    let text: String
    var translation: String?
}

enum Transcript {
    /// Subtitles are kept next to the media file so they are only made once.
    static func file(for media: URL) -> URL { media.appendingPathExtension("json") }

    static func load(for media: URL) -> [Line] {
        (try? Data(contentsOf: file(for: media)))
            .flatMap { try? JSONDecoder().decode([Line].self, from: $0) } ?? []
    }

    static func save(_ lines: [Line], for media: URL) {
        try? JSONEncoder().encode(lines).write(to: file(for: media))
    }

    /// Generated subtitles if there are any, otherwise an .srt file with the same name.
    static func subtitles(for media: URL) -> [Line] {
        guard media.isFileURL else { return [] }
        let made = load(for: media)
        if !made.isEmpty { return made }
        let srt = media.deletingPathExtension().appendingPathExtension("srt")
        return (try? String(contentsOf: srt, encoding: .utf8)).map(parse(srt:)) ?? []
    }

    static func parse(srt: String) -> [Line] {
        func seconds(_ stamp: Substring) -> Double? {
            let parts = stamp.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
                .split(separator: ":").compactMap { Double($0) }
            return parts.count == 3 ? parts[0] * 3600 + parts[1] * 60 + parts[2] : nil
        }
        return srt.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n").compactMap { block in
            let rows = block.split(separator: "\n")
            guard let t = rows.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let stamps = rows[t].split(separator: " ")
            guard stamps.count >= 3, let start = seconds(stamps[0]), let end = seconds(stamps[2]) else { return nil }
            return Line(start: start, end: end, text: rows[(t + 1)...].joined(separator: "\n"))
        }
    }

    /// The .srt text of the lines, either the original words or the translation.
    static func srt(_ lines: [Line], translated: Bool) -> String {
        func stamp(_ seconds: Double) -> String {
            let ms = Int((max(seconds, 0) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return lines.compactMap { line in (translated ? line.translation : line.text).map { (line, $0) } }
            .enumerated().map { n, item in
                "\(n + 1)\n\(stamp(item.0.start)) --> \(stamp(item.0.end))\n\(item.1)\n"
            }.joined(separator: "\n")
    }

    /// Writes "name.srt" and, when there is a translation, "name.<language>.srt" next to the media.
    static func export(_ lines: [Line], for media: URL) {
        let base = media.deletingPathExtension()
        try? srt(lines, translated: false).write(to: base.appendingPathExtension("srt"), atomically: true, encoding: .utf8)
        if lines.contains(where: { $0.translation != nil }) {
            try? srt(lines, translated: true).write(
                to: base.appendingPathExtension(Captions.language + ".srt"), atomically: true, encoding: .utf8)
        }
    }

    /// The subtitle files belonging to a media file.
    static func files(for media: URL) -> [URL] {
        let base = media.deletingPathExtension()
        return ([base.appendingPathExtension("srt")]
            + Captions.languages.map { base.appendingPathExtension($0.code + ".srt") })
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Speech to text, on this device.
    static func make(from media: URL, language: String) async throws -> [Line] {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language))
        else { throw CocoaError(.featureUnsupported) }
        let transcriber = SpeechTranscriber(locale: locale, preset: .timeIndexedTranscriptionWithAlternatives)
        // The first use of a language downloads Apple's speech model.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let results = Task {
            var lines: [Line] = []
            for try await result in transcriber.results {
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    lines.append(Line(start: result.range.start.seconds, end: result.range.end.seconds, text: text))
                }
            }
            return lines
        }
        if let last = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: media)) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return sentences(try await results.value, spaced: !language.hasPrefix("ja") && !language.hasPrefix("zh"))
    }

    /// The recogniser returns short fragments; join them into readable lines.
    /// A line ends at punctuation, at a pause, or when it gets long.
    static func sentences(_ parts: [Line], spaced: Bool) -> [Line] {
        var lines: [Line] = []
        for part in parts {
            if let last = lines.last, part.start - last.end < 1, last.text.count < 70,
               !".?!。？！".contains(last.text.last ?? " ") {
                lines[lines.count - 1] = Line(start: last.start, end: part.end,
                                              text: last.text + (spaced ? " " : "") + part.text)
            } else {
                lines.append(part)
            }
        }
        return lines
    }

    /// The sentence with every word turned into a tappable link.
    static func tappable(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        let tokenizer = NLTokenizer(unit: .word)   // also splits Japanese and Korean
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            var parts = URLComponents()
            parts.scheme = "word"
            parts.path = String(text[range])
            if let start = AttributedString.Index(range.lowerBound, within: result),
               let end = AttributedString.Index(range.upperBound, within: result) {
                result[start..<end].link = parts.url
            }
            return true
        }
        return result
    }
}

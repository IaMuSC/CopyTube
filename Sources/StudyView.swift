import SwiftUI
import AVKit
import Translation

/// Video on top, subtitles below that follow along like song lyrics.
struct StudyView: View {
    let url: URL
    @State private var player: AVPlayer
    @State private var lines: [Line] = []
    @State private var time = 0.0
    @State private var observer: Any?
    @State private var busy = false
    @State private var error: String?
    @State private var translation: TranslationSession.Configuration?
    @State private var word: Word?
    @State private var failures = 0
    @AppStorage("studyLanguage") private var language = "en-US"

    init(url: URL) {
        self.url = url
        _player = State(initialValue: AVPlayer(url: url))
    }

    private var current: UUID? { lines.last { $0.start <= time }?.id }

    var body: some View {
        VStack(spacing: 0) {
            VideoPlayer(player: player).frame(height: 240)
            if lines.isEmpty { setup } else { lyrics }
        }
        .onAppear {
            Browser.music.web.pauseAllMediaPlayback()
            lines = Transcript.load(for: url)
            failures = 0
            if lines.contains(where: { $0.translation == nil }) { translate() }   // failed last time
            observer = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.3, preferredTimescale: 600), queue: .main) { time = $0.seconds }
            player.play()
        }
        .onDisappear {
            player.pause()
            if let observer { player.removeTimeObserver(observer) }
        }
        .translationTask(translation) { session in
            do {
                let missing = lines.filter { $0.translation == nil }
                let requests = missing.map {
                    TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id.uuidString)
                }
                for response in try await session.translations(from: requests) {
                    if let i = lines.firstIndex(where: { $0.id.uuidString == response.clientIdentifier }) {
                        lines[i].translation = response.targetText
                    }
                }
                Transcript.save(lines, for: url)
                self.error = nil
            } catch {
                self.error = String(localized: "翻譯失敗：\(error.localizedDescription)")
                failures += 1
                if failures < 3 {
                    try? await Task.sleep(for: .seconds(2))
                    translation?.invalidate()     // runs this task again
                }
            }
        }
        .sheet(item: $word) { WordView(word: $0) }
    }

    /// A tapped word is looked up in the sentence of the line it was tapped in.
    private func openWord(in sentence: String) -> OpenURLAction {
        OpenURLAction { link in
            guard link.scheme == "word",
                  let text = URLComponents(url: link, resolvingAgainstBaseURL: false)?.path
            else { return .systemAction }
            player.pause()
            word = Word(text: text, sentence: sentence)
            return .handled
        }
    }

    private var setup: some View {
        Form {
            Picker("影片語言", selection: $language) {
                Text("英文").tag("en-US")
                Text("日文").tag("ja-JP")
                Text("韓文").tag("ko-KR")
                Text("中文").tag("zh-TW")
            }
            Button("產生雙語字幕") { make() }.disabled(busy)
            if busy { HStack { ProgressView(); Text("辨識中，長影片需要幾分鐘") } }
            if let error { Text(error).foregroundStyle(.red) }
        }
    }

    private var lyrics: some View {
        ScrollViewReader { scroll in
            List(lines) { line in
                HStack(alignment: .top) {
                    // Tap the arrow to jump there; tap a word to study it.
                    Button { player.seek(to: CMTime(seconds: line.start, preferredTimescale: 600)); player.play() } label: {
                        Image(systemName: line.id == current ? "speaker.wave.2.fill" : "play.circle")
                    }
                    .buttonStyle(.borderless)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Transcript.tappable(line.text)).tint(.primary)
                            .font(line.id == current ? .title3.bold() : .body)
                            .environment(\.openURL, openWord(in: line.text))
                        if let translated = line.translation { Text(translated).foregroundStyle(.secondary) }
                    }
                }
                .id(line.id)
                .listRowBackground(line.id == current ? Color.accentColor.opacity(0.12) : nil)
            }
            .listStyle(.plain)
            .safeAreaInset(edge: .bottom) { if let error { Text(error).font(.caption).foregroundStyle(.red) } }
            .onChange(of: current) { _, id in withAnimation { scroll.scrollTo(id, anchor: .center) } }
        }
    }

    /// Into the iPhone's language; nothing to do if the video already uses it.
    private func translate() {
        let source = Locale.Language(identifier: language), target = Locale.current.language
        guard source.languageCode != target.languageCode else { return }
        if translation == nil { translation = .init(source: source, target: target) } else { translation?.invalidate() }
    }

    private func make() {
        busy = true
        error = nil
        Task {
            do {
                lines = try await Transcript.make(from: url, language: language)
                if lines.isEmpty { error = String(localized: "沒有辨識到語音") }
                Transcript.save(lines, for: url)
                failures = 0
                translate()
            } catch { self.error = String(localized: "辨識失敗：\(error.localizedDescription)") }
            busy = false
        }
    }
}

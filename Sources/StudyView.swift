import SwiftUI
import AVKit
import Translation
import UniformTypeIdentifiers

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
    @State private var importing: Bool?          // true: a translation file, false: the original
    @State private var settings = false
    @State private var progress: String?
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
            lines = Transcript.subtitles(for: url)
            failures = 0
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
        .sheet(isPresented: $settings) { AISettingsView() }
        .toolbar { subtitleMenu }
        .fileImporter(isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } }),
                      allowedContentTypes: [UTType(filenameExtension: "srt") ?? .plainText, .plainText]) { [importing] result in
            if case .success(let file) = result { read(file, asTranslation: importing == true) }
        }
    }

    private var subtitleMenu: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("翻譯成", selection: Binding(get: { Captions.language }, set: { Captions.language = $0 })) {
                    ForEach(Captions.languages, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
                }
                .pickerStyle(.menu)
                Button("AI 翻譯", systemImage: "sparkles") { AI.ready ? translateWithAI() : (settings = true) }
                    .disabled(lines.isEmpty || progress != nil)
                Divider()
                Button("匯入原文字幕檔", systemImage: "square.and.arrow.down") { importing = false }
                Button("匯入譯文字幕檔", systemImage: "square.and.arrow.down.on.square") { importing = true }
                    .disabled(lines.isEmpty)
                ForEach(Transcript.files(for: url), id: \.self) { file in
                    ShareLink(item: file) { Label(file.lastPathComponent, systemImage: "square.and.arrow.up") }
                }
                Divider()
                Button("字幕提早 0.5 秒", systemImage: "gobackward") { shift(-0.5) }.disabled(lines.isEmpty)
                Button("字幕延後 0.5 秒", systemImage: "goforward") { shift(0.5) }.disabled(lines.isEmpty)
                Button("AI 翻譯設定", systemImage: "gearshape") { settings = true }
            } label: { Label("字幕", systemImage: "captions.bubble") }
        }
    }

    private func keep() {
        Transcript.save(lines, for: url)
        Transcript.export(lines, for: url)
    }

    private func shift(_ seconds: Double) {
        lines = lines.map { Line(start: max($0.start + seconds, 0), end: max($0.end + seconds, 0),
                                 text: $0.text, translation: $0.translation) }
        keep()
    }

    /// A translation file is matched to the lines by time; an original file replaces them.
    private func read(_ file: URL, asTranslation: Bool) {
        let allowed = file.startAccessingSecurityScopedResource()
        defer { if allowed { file.stopAccessingSecurityScopedResource() } }
        let found = (try? String(contentsOf: file, encoding: .utf8)).map(Transcript.parse(srt:)) ?? []
        guard !found.isEmpty else { return error = String(localized: "讀不到字幕，請選 UTF-8 的 .srt 檔") }
        error = nil
        lines = asTranslation ? Captions.paired(lines, with: found) : found
        keep()
    }

    private func translateWithAI() {
        error = nil
        progress = "0/\(lines.count)"
        Task {
            var done: Set<Int> = []
            do {
                try await AI.translate(lines, id: url.lastPathComponent, title: url.deletingPathExtension().lastPathComponent,
                                       position: { time }) { i, text in
                    lines[i].translation = text
                    done.insert(i)
                    progress = "\(done.count)/\(lines.count)"
                }
                keep()
            } catch { self.error = String(localized: "翻譯失敗：\(error.localizedDescription)") }
            progress = nil
        }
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
            .safeAreaInset(edge: .bottom) {
                if let progress { Label(progress, systemImage: "sparkles").font(.caption) }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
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

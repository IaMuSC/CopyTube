import SwiftUI
import AVKit
import Combine
import MediaPlayer

/// Something to play: a local file or a stream address.
struct Media: Identifiable {
    let url: URL
    let title: String
    var videoID: String? = nil
    var streaming: Streaming? = nil
    var id: URL { url }

    /// YouTube's addresses stop working after some hours; the time is written in them.
    var expired: Bool {
        guard let match = url.absoluteString.firstMatch(of: #/[/?&]expire[/=](\d+)/#),
              let until = Double(match.1) else { return false }
        return Date().timeIntervalSince1970 > until - 300
    }
}

/// The app's own full-screen player.
struct PlayerScreen: View {
    let media: Media
    @ObservedObject var model: PlayerModel
    @Environment(\.dismiss) private var dismiss
    @State private var controls = true
    @State private var hint: String?
    @State private var dragStart: Float?
    @State private var vertical: Bool?
    @State private var studying = false
    @State private var aiSettings = false
    @AppStorage("aiLive") private var aiLive = false
    @State private var downloading: VideoID?
    @State private var browsing = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoSurface(model: model).ignoresSafeArea()
            gestures
            VStack {
                Spacer()
                if model.showSubtitle, let text = model.subtitle {
                    Text(text).multilineTextAlignment(.center).foregroundStyle(.white)
                        .padding(8).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.bottom, controls ? 130 : 24)
                }
            }
            .allowsHitTesting(false)
            if controls { overlay }
            if let hint {
                Text(hint).font(.title2.bold()).foregroundStyle(.white)
                    .padding().background(.black.opacity(0.7), in: Capsule()).allowsHitTesting(false)
            }
            SystemVolume(view: model.volumeView).frame(width: 1, height: 1).opacity(0.01)
        }
        .statusBarHidden(!controls)
        .onAppear {
            Orientation.set(.landscape)
            // Picture in Picture: go back to the page underneath, upright.
            model.pictureStarted = { close(keepPlaying: true) }
        }
        .persistentSystemOverlays(controls ? .automatic : .hidden)
        .sheet(isPresented: $browsing) { DownloadsView(closable: true) }
        .sheet(isPresented: $aiSettings, onDismiss: { model.reloadSubtitles() }) { AISettingsView() }
        .onChange(of: model.aiError) { _, error in if let error { flash(error) } }
        .sheet(item: $downloading) { DownloadSheet(videoID: $0.id) }
        .fullScreenCover(isPresented: $studying, onDismiss: { model.reloadSubtitles(); Orientation.set(.landscape) }) {
            NavigationStack {
                StudyView(url: media.url).toolbar { Button("返回播放器") { studying = false } }
            }
        }
    }

    // Left half: double tap -10 s, drag for brightness. Right half: +10 s, volume.
    private var gestures: some View {
        GeometryReader { area in
            HStack(spacing: 0) {
                side(forward: false, height: area.size.height)
                side(forward: true, height: area.size.height)
            }
        }
    }

    private func side(forward: Bool, height: CGFloat) -> some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture(count: 2) {
                model.skip(forward ? 10 : -10)
                flash(forward ? String(localized: "快進 10 秒") : String(localized: "後退 10 秒"))
            }
            .onTapGesture { controls.toggle() }
            .gesture(DragGesture(minimumDistance: 15)
                .onChanged { drag in
                    // Decide once per swipe: only up-and-down swipes change anything.
                    if vertical == nil { vertical = abs(drag.translation.height) > abs(drag.translation.width) * 1.5 }
                    guard vertical == true else { return }
                    let start = dragStart ?? (forward ? model.volume : Float(model.brightness))
                    dragStart = start
                    let value = min(max(start - Float(drag.translation.height / height) * 1.3, 0), 1)
                    if forward { model.volume = value } else { model.brightness = CGFloat(value) }
                    let label = forward ? String(localized: "音量") : String(localized: "亮度")
                    flash("\(label) \(Int(value * 100))%")
                }
                .onEnded { _ in dragStart = nil; vertical = nil })
    }

    private func flash(_ text: String) {
        hint = text
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            if hint == text { hint = nil }
        }
    }

    private var overlay: some View {
        VStack {
            HStack(spacing: 18) {
                Button { close(keepPlaying: false) } label: { Image(systemName: "chevron.left").font(.title2).frame(width: 44, height: 36) }
                    .keyboardShortcut(.cancelAction)
                Text(media.title).lineLimit(1).font(.subheadline)
                Spacer()
                if let id = media.videoID {
                    Button { downloading = VideoID(id: id) } label: { Label("下載", systemImage: "arrow.down.circle.fill") }
                }
                Button { browsing = true } label: { Image(systemName: "list.triangle") }
                if let streaming = media.streaming {
                    Menu(model.quality == 0 ? String(localized: "自動") : "\(model.quality)p") {
                        Button("自動（流暢度優先）") { model.quality = 0 }
                        ForEach(streaming.heights, id: \.self) { height in
                            Button("\(height)p") { model.quality = height }
                        }
                    }
                }
                if let audios = media.streaming?.audios, audios.count > 1 {
                    Menu {
                        ForEach(audios) { track in
                            Button {
                                model.audio = track.original ? nil : track.id
                            } label: {
                                let name = Locale.current.localizedString(forIdentifier: track.language) ?? track.language
                                Text(track.original ? "\(name)（原音）" : "\(name)（配音）")
                            }
                        }
                    } label: { Image(systemName: "waveform").frame(minWidth: 36, minHeight: 44) }
                        .accessibilityLabel(Text("音軌"))
                }
                #if !targetEnvironment(macCatalyst)
                Button { Orientation.set(Orientation.isLandscape ? .portrait : .landscape) } label: {
                    Image(systemName: "rotate.right")
                }
                #endif
                Button { model.togglePictureInPicture() } label: { Image(systemName: "pip.enter").frame(minWidth: 36, minHeight: 44) }
                    .accessibilityLabel(Text("子母畫面"))
                Button { close(keepPlaying: true) } label: { Image(systemName: "headphones").frame(minWidth: 36, minHeight: 44) }
                    .accessibilityLabel(Text("背景播放"))
            }
            Spacer()
            VStack(spacing: 10) {
                Slider(value: Binding(get: { model.time }, set: { model.seek($0) }), in: 0...max(model.length, 1))
                HStack {
                    Button { close(keepPlaying: false) } label: { Image(systemName: "arrow.uturn.backward.circle.fill") }
                        .accessibilityLabel(Text("返回"))
                    Text("\(clock(model.time)) / \(clock(model.length))").font(.caption.monospacedDigit())
                    Spacer()
                    Button { model.togglePlay() } label: {
                        Image(systemName: model.playing ? "pause.fill" : "play.fill").font(.title)
                    }
                    Spacer()
                    Menu("\(model.speed.formatted())x") {
                        ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 2, 3, 4, 5], id: \.self) { speed in
                            Button("\(speed.formatted())x") { model.speed = speed }
                        }
                    }
                    Button(model.loopLabel) { model.cycleLoop() }
                    Menu {
                        Button(model.showSubtitle ? "隱藏字幕" : "顯示字幕", systemImage: "captions.bubble") {
                            model.showSubtitle.toggle()
                            if !model.hasSubtitles {
                                flash(model.loadingSubtitles ? String(localized: "字幕讀取中") : String(localized: "這部影片沒有字幕"))
                            }
                        }
                        Toggle("AI 即時翻譯", systemImage: "sparkles", isOn: Binding(get: { aiLive }, set: { on in
                            aiLive = on
                            if on && !AI.ready { aiSettings = true } else { model.reloadSubtitles() }
                        }))
                        Button("AI 翻譯設定", systemImage: "gearshape") { aiSettings = true }
                        if media.videoID != nil {
                            Picker("翻譯成", selection: Binding(get: { Captions.language },
                                                            set: { Captions.language = $0; model.reloadSubtitles() })) {
                                ForEach(Captions.languages, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
                            }
                            .pickerStyle(.menu)
                            Toggle("朗讀配音", systemImage: "waveform.and.person.filled",
                                   isOn: Binding(get: { model.dubbing }, set: { on in
                                       model.dubbing = on
                                       if on && !model.canDub { flash(String(localized: "沒有譯文可以朗讀")) }
                                   }))
                        }
                    } label: {
                        Image(systemName: model.showSubtitle ? "captions.bubble.fill" : "captions.bubble")
                            .frame(minWidth: 36, minHeight: 44)
                    }
                    .accessibilityLabel(Text("字幕"))
                    if media.url.isFileURL {
                        Button { model.pause(); Orientation.set(.portrait); studying = true } label: { Image(systemName: "character.book.closed") }
                    }
                }
            }
        }
        .font(.title3)
        .fontDesign(.rounded)
        .tint(Theme.orange)
        .foregroundStyle(.white)
        .padding()
        #if targetEnvironment(macCatalyst)
        .padding(.top, 36)
        #endif
        // The dimming must not swallow taps meant for the gesture areas underneath.
        .background(Color.black.opacity(0.25).ignoresSafeArea().allowsHitTesting(false))
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    /// Turning and closing at the same moment stutters, so turn first, then close.
    /// Opens the player above whatever screen is showing.
    static func presentOnTop() {
        var top = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        let screen = UIHostingController(rootView: NowPlayingScreen())
        screen.modalPresentationStyle = .fullScreen
        top?.present(screen, animated: true)
    }

    /// Back leaves the player for the page it came from; "keep playing" goes on in the background.
    private func close(keepPlaying: Bool) {
        if !keepPlaying { NowPlaying.shared.leave() }
        let turning = Orientation.isLandscape
        Orientation.set(.portrait)
        Task {
            if turning { try? await Task.sleep(for: .milliseconds(350)) }
            dismiss()
        }
    }
}

@MainActor
final class PlayerModel: ObservableObject {
    let player: AVPlayer
    let layer = AVPlayerLayer()
    let surface = Surface()
    var pictureStarted: () -> Void = {}
    private let pipEvents = PictureEvents()
    let volumeView = MPVolumeView()
    private let url: URL
    private let title: String
    private var pip: AVPictureInPictureController?
    private var observer: Any?
    private var lines: [Line] = []
    private let videoID: String?
    var hasSubtitles: Bool { !lines.isEmpty }
    private(set) var loadingSubtitles = false
    private var subscriptions: Set<AnyCancellable> = []

    @Published var time = 0.0
    @Published var length = 0.0
    @Published var playing = false
    @Published var showSubtitle = true
    @Published var loopStart: Double?
    @Published var loopEnd: Double?
    /// 0: follow the network speed. Remembered for next time.
    @Published var quality = UserDefaults.standard.integer(forKey: "quality") {
        didSet {
            UserDefaults.standard.set(quality, forKey: "quality")
            rebuild()
        }
    }
    /// A dubbed sound track, or nil for the original. Chosen per video.
    @Published var audio: String? { didSet { rebuild() } }

    private func rebuild() {
        let now = time
        player.replaceCurrentItem(with: makeItem())
        seek(now)
        if playing { player.play() }
    }

    /// Replaces YouTube's translation with the AI's, a block ahead of what is being watched.
    private var translating: Task<Void, Never>?
    @Published var aiError: String?

    func translateLive() {
        translating?.cancel()
        aiError = nil
        guard UserDefaults.standard.bool(forKey: "aiLive"), AI.ready, !lines.isEmpty else { return }
        let source = lines, id = videoID ?? url.lastPathComponent
        translating = Task {
            do {
                try await AI.translate(source, id: id, title: title, position: { self.time }) { i, text in
                    if !Task.isCancelled, i < self.lines.count { self.lines[i].translation = text }
                }
            } catch {
                if !Task.isCancelled { aiError = error.localizedDescription }
            }
        }
    }

    /// Reads the translated subtitles aloud over a quietened video.
    @Published var dubbing = false {
        didSet {
            player.volume = dubbing ? 0.12 : 1
            spoken = nil
            if !dubbing { voice.stopSpeaking(at: .immediate) }
        }
    }
    private let voice = AVSpeechSynthesizer()
    private var spoken: String?
    var canDub: Bool { lines.contains { $0.translation != nil } }

    private func speak() {
        guard dubbing, playing, let line = currentLine, let text = line.translation, text != spoken else { return }
        spoken = text
        voice.stopSpeaking(at: .immediate)   // never fall behind the picture
        let words = AVSpeechUtterance(string: text)
        words.voice = AVSpeechSynthesisVoice(language: Captions.language)
        // Hurry when there is a lot to say in little time, and when the video is sped up.
        let crowded = Double(text.utf8.count) / max(line.end - line.start, 1) > 14
        words.rate = min(AVSpeechUtteranceDefaultSpeechRate * (crowded ? 1.15 : 1) * max(1, speed.squareRoot()),
                         AVSpeechUtteranceMaximumSpeechRate)
        voice.speak(words)
    }
    private let streaming: Streaming?
    private var loader: AVAssetResourceLoaderDelegate?   // the asset only holds it weakly

    private func makeItem() -> AVPlayerItem {
        let item: AVPlayerItem
        if let streaming {
            (item, loader) = streaming.item(height: quality, audio: audio)
        } else {
            item = AVPlayerItem(url: url)
        }
        item.audioTimePitchAlgorithm = .timeDomain   // keeps voices natural up to 5x
        return item
    }

    @Published var speed: Float = 1 {
        didSet {
            player.defaultRate = speed
            if playing { player.rate = speed }
        }
    }

    init(media: Media) {
        url = media.url
        title = media.title
        videoID = media.videoID
        streaming = media.streaming
        player = AVPlayer()
        player.replaceCurrentItem(with: makeItem())
        layer.player = player
        layer.videoGravity = .resizeAspect
        surface.layer.addSublayer(layer)
        if AVPictureInPictureController.isPictureInPictureSupported() {
            pip = AVPictureInPictureController(playerLayer: layer)
            pip?.delegate = pipEvents
        }
        pipEvents.restore = { PlayerScreen.presentOnTop() }
        pipEvents.started = { [weak self] in self?.pictureStarted() }
        reloadSubtitles()
        for (name, entering) in [(UIApplication.didEnterBackgroundNotification, true),
                                 (UIApplication.willEnterForegroundNotification, false)] {
            NotificationCenter.default.publisher(for: name)
                .sink { [weak self] _ in MainActor.assumeIsolated { self?.background(entering) } }
                .store(in: &subscriptions)
        }
    }

    func reloadSubtitles() {
        translating?.cancel()
        guard let videoID else {
            lines = Transcript.subtitles(for: url)
            return translateLive()
        }
        loadingSubtitles = true
        lines = []
        spoken = nil
        voice.stopSpeaking(at: .immediate)
        Task {
            let wanted = Captions.language
            let loaded = await Captions.load(videoID: videoID)
            guard wanted == Captions.language else { return }   // another language was picked meanwhile
            lines = loaded
            loadingSubtitles = false
            translateLive()
        }
    }

    private var currentLine: Line? {
        guard let line = lines.last(where: { $0.start <= time }), time <= line.end + 0.5 else { return nil }
        return line
    }

    var subtitle: String? {
        guard let line = currentLine else { return nil }
        return [line.text, line.translation].compactMap(\.self).joined(separator: "\n")
    }

    func play() {
        // Paused for hours: fetch a new address first.
        if NowPlaying.shared.model === self, NowPlaying.shared.media?.expired == true { return NowPlaying.shared.renew() }
        if observer == nil {
            observer = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.2, preferredTimescale: 600), queue: .main) { [weak self] now in
                MainActor.assumeIsolated { self?.tick(now.seconds) }
            }
        }
        // At the end there is nothing left to play: start over.
        if length > 0, time >= length - 0.5 { seek(0) }
        player.defaultRate = speed
        player.play()
        playing = true
    }

    private func tick(_ now: Double) {
        time = now
        let total = player.currentItem?.duration.seconds ?? 0
        length = total.isFinite ? total : 0
        playing = player.timeControlStatus != .paused
        if let a = loopStart, let b = loopEnd, now >= b { seek(a) }
        speak()
    }

    func pause() {
        player.pause()
        playing = false
        voice.stopSpeaking(at: .immediate)
        spoken = nil
    }
    func togglePlay() { playing ? pause() : play() }
    /// This player is being thrown away.
    func stop() {
        pause()
        translating?.cancel()
        if let observer { player.removeTimeObserver(observer); self.observer = nil }
        pictureStarted = {}           // holds the player screen, which holds this model
        surface.removeFromSuperview() // it may be parked in the window for Picture in Picture
    }

    func seek(_ seconds: Double) {
        time = seconds
        voice.stopSpeaking(at: .immediate)
        spoken = nil
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    func skip(_ seconds: Double) { seek(min(max(time + seconds, 0), max(length, 0))) }

    var loopLabel: String { loopStart == nil ? "A-B" : loopEnd == nil ? "A-…" : "A-B ✓" }

    /// First tap marks A, second marks B, third clears.
    func cycleLoop() {
        if loopStart == nil { loopStart = time }
        else if loopEnd == nil, let a = loopStart, time > a + 0.5 { loopEnd = time }
        else { loopStart = nil; loopEnd = nil }
    }

    /// Video stops in the background unless the layer lets go of the player.
    func background(_ entering: Bool) {
        if pip?.isPictureInPictureActive != true { layer.player = entering ? nil : player }
    }

    /// The small window needs the video layer to stay on screen somewhere, even out of sight.
    func park() {
        guard pip?.isPictureInPictureActive == true,
              let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow else { return }
        surface.frame = CGRect(x: 0, y: 0, width: 160, height: 90)
        window.insertSubview(surface, at: 0)
    }

    func togglePictureInPicture() {
        guard let pip else { return }
        pip.isPictureInPictureActive ? pip.stopPictureInPicture() : pip.startPictureInPicture()
    }

    // iOS has no public call to set the system volume; this drives the system's own slider.
    private var slider: UISlider? { volumeView.subviews.compactMap { $0 as? UISlider }.first }
    var volume: Float {
        get { AVAudioSession.sharedInstance().outputVolume }
        set { slider?.value = newValue }
    }

    private var screen: UIScreen? { (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen }
    var brightness: CGFloat {
        get { screen?.brightness ?? 0.5 }
        set { screen?.brightness = newValue }
    }
}

final class Surface: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.sublayers?.first?.frame = bounds
    }
}

private final class PictureEvents: NSObject, AVPictureInPictureControllerDelegate {
    var started: () -> Void = {}
    var restore: () -> Void = {}
    // The "back to full screen" button in the small window.
    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void) {
        restore()
        done(true)
    }
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) { started() }
}

private struct VideoSurface: UIViewRepresentable {
    let model: PlayerModel

    func makeCoordinator() -> PlayerModel { model }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        model.surface.frame = container.bounds
        model.surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(model.surface)
        return container
    }

    func updateUIView(_ view: UIView, context: Context) {}

    static func dismantleUIView(_ view: UIView, coordinator: PlayerModel) { coordinator.park() }
}

private struct SystemVolume: UIViewRepresentable {
    let view: MPVolumeView
    func makeUIView(context: Context) -> MPVolumeView { view }
    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

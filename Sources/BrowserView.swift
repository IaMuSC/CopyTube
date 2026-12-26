import SwiftUI
import WebKit

final class Browser: ObservableObject {
    /// The Music tab's page, shared so other players can pause it.
    static let music = Browser()
    let sound = WebSound()
    /// Only pages opened for watching hand their full-screen button to the app.
    private var takesFullscreen = false

    convenience init(takesFullscreen: Bool) {
        self.init()
        self.takesFullscreen = takesFullscreen
    }

    lazy var web: WKWebView = {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true

        let script = Bundle.main.url(forResource: "inject", withExtension: "js")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let defaults = UserDefaults.standard
        let flags = """
            window.mytubeBlockShorts = \(defaults.bool(forKey: "blockShorts"));
            window.mytubeSubsHome = \(defaults.object(forKey: "subsHome") as? Bool ?? true);

            """
        config.userContentController.addUserScript(
            WKUserScript(source: flags + script, injectionTime: .atDocumentStart, forMainFrameOnly: true))

        config.userContentController.add(sound, name: "sound")
        if takesFullscreen { config.userContentController.add(sound, name: "fullscreen") }
        config.userContentController.addUserScript(
            WKUserScript(source: WebSound.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let view = WKWebView(frame: .zero, configuration: config)
        #if targetEnvironment(macCatalyst)
        // Without a Safari version in this line YouTube serves only 360p to the page.
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        #endif
        view.allowsBackForwardNavigationGestures = true
        return view
    }()
}

struct BrowserView: View {
    let url: URL
    var closable = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var browser: Browser
    @State private var notice: String?
    @State private var choosing: VideoID?
    @State private var showingPlayer = false
    @State private var lastVideo: String?
    @State private var onVideo = false   // the toolbar redraws when this changes
    @State private var pageURL: URL?
    @ObservedObject private var favorites = Favorites.shared
    @State private var loading = false
    @State private var listName: String?
    @State private var sorting = false
    @State private var showingDownloads = false
    var series: String?
    private var web: WKWebView { browser.web }

    init(url: URL, closable: Bool = true, series: String? = nil) {
        self.url = url
        self.series = series
        self.closable = closable
        _browser = StateObject(wrappedValue: closable ? Browser(takesFullscreen: true) : .music)
    }

    var body: some View {
        WebView(web: web, url: Region.current.apply(to: url))
            // The bar sits below the page, so it never covers the video or its controls.
            .safeAreaInset(edge: .bottom, spacing: 0) { VStack(spacing: 0) { MiniPlayerBar(); toolbar } }
            // Only one thing should make sound: opening YouTube stops the music.
            .onAppear {
                if closable { Browser.music.web.pauseAllMediaPlayback() }
                if let series { listName = series }
            }
            // Opening a video on the page goes straight to the app's player.
            .onReceive(web.publisher(for: \.url)) { pageChanged($0) }
            .onReceive(browser.sound.fullscreen) { if let id = videoID(web.url) { openPlayer(id) } }
            .onReceive(NowPlaying.shared.$resume) { carryOn($0) }
            // The player was closed: the page may play its video again.
            .onReceive(NowPlaying.shared.$media.dropFirst()) { if $0 == nil { web.setAllMediaPlaybackSuspended(false) } }
            .fullScreenCover(isPresented: $showingPlayer) { NowPlayingScreen() }
            .sheet(item: Binding(get: { listName.map(VideoID.init) }, set: { listName = $0?.id })) { list in
                EpisodeList(name: list.id, open: { web.load(URLRequest(url: $0)) }, search: { await collect(list.id) })
            }
            .overlay { if loading { ProgressView().controlSize(.large).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
            .overlay { if sorting { ProgressView("整理集數中…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
            .sheet(isPresented: $showingDownloads) { DownloadsView(closable: true) }
            .sheet(item: $choosing) { DownloadSheet(videoID: $0.id) }
            .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {}
    }

    private var toolbar: some View {
        HStack {
            item("首頁", "house.fill") {
                if closable { dismiss() } else { web.load(URLRequest(url: Region.current.apply(to: url))) }
            }
            item("返回", "chevron.left") { web.goBack() }
            item("最愛", favorites.contains(pageURL) ? "heart.fill" : "heart") {
                if !favorites.toggle(url: web.url, title: web.title) { notice = String(localized: "請先打開一部影片") }
            }
            item("下載", "arrow.down.circle.fill") { chooseDownload() }
            item("筆記", "sparkles") { sendToNotebook() }
            if closable && onVideo {
                item("全螢幕", "arrow.up.left.and.arrow.down.right") {
                    if let id = videoID(web.url) { openPlayer(id) }
                }
            }
            Menu {
                Button("播放器", systemImage: "play.tv") {
                    if let id = videoID(web.url) { openPlayer(id) } else { notice = String(localized: "請先打開一部影片") }
                }
                Button("照集數排序", systemImage: "list.number") { sortEpisodes() }
                Button("只看播放清單", systemImage: "rectangle.stack") { showPlaylists() }
                Button("子母畫面", systemImage: "pip") {
                    web.evaluateJavaScript("document.querySelector('video')?.webkitSetPresentationMode('picture-in-picture')")
                }
                Button("下一頁", systemImage: "chevron.right") { web.goForward() }
                Button("重新整理", systemImage: "arrow.clockwise") { web.reload() }
            } label: { itemLabel("更多", "ellipsis") }
        }
        .padding(.vertical, 4)
        .background(.bar)
        .tint(Theme.orange)
    }

    private func item(_ title: LocalizedStringKey, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { itemLabel(title, icon) }
    }

    private func itemLabel(_ title: LocalizedStringKey, _ icon: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon).font(.title3).frame(height: 24)
            Text(title).font(.caption2)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func videoID(_ page: URL?) -> String? {
        guard let page, page.path == "/watch" else { return nil }
        return URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
    }

    private func chooseDownload() {
        // Not on a video: show what has been downloaded instead.
        guard let id = videoID(web.url) else { return showingDownloads = true }
        choosing = VideoID(id: id)
    }

    private func searchWords(_ page: URL?) -> String? {
        guard let page, page.path == "/results" else { return nil }
        return URLComponents(url: page, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "search_query" }?.value?.replacingOccurrences(of: "+", with: " ")
    }

    /// Scrolls the current page and reads the videos on it.
    private func videosOnPage() async -> [FoundVideo] {
        let out = try? await web.callAsyncJavaScript(Episodes.script, contentWorld: .page) as? String
        return out.flatMap { try? JSONDecoder().decode([FoundVideo].self, from: Data($0.utf8)) } ?? []
    }

    /// Goes to the search for `name` if needed, then reads it.
    private func collect(_ name: String) async -> [FoundVideo] {
        if searchWords(web.url) != name {
            var parts = URLComponents(string: "https://m.youtube.com/results")!
            parts.queryItems = [URLQueryItem(name: "search_query", value: name)]
            web.load(URLRequest(url: Region.current.apply(to: parts.url!)))
            try? await Task.sleep(for: .seconds(5))
        }
        return await videosOnPage()
    }

    /// Shows the saved list, or makes one the first time.
    private func sortEpisodes() {
        let name = searchWords(web.url) ?? web.title ?? ""
        if SeriesStore.shared.lists[name] != nil { return listName = name }
        sorting = true
        Task {
            let found = await videosOnPage()
            sorting = false
            if found.isEmpty { return notice = String(localized: "這一頁沒有找到影片") }
            SeriesStore.shared.lists[name] = Episodes.sorted(found)
            listName = name
        }
    }

    /// Series are usually kept in order inside a playlist.
    private func showPlaylists() {
        guard let page = web.url, page.path == "/results",
              var parts = URLComponents(url: page, resolvingAgainstBaseURL: false)
        else { return notice = String(localized: "請先搜尋") }
        parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "sp" }
            + [URLQueryItem(name: "sp", value: "EgIQAw==")]   // YouTube's "playlists only" filter
        if let url = parts.url { web.load(URLRequest(url: url)) }
    }

    /// Back from the player: the page's video continues where the player was.
    private func carryOn(_ resume: (videoID: String, seconds: Double)?) {
        guard closable, let resume, videoID(web.url) == resume.videoID else { return }
        NowPlaying.shared.resume = nil
        Task {
            await web.setAllMediaPlaybackSuspended(false)
            _ = try? await web.callAsyncJavaScript(
                "const v = document.querySelector('video'); if (v) { v.currentTime = seconds; await v.play(); }",
                arguments: ["seconds": resume.seconds], contentWorld: .page)
        }
    }

    private func pageChanged(_ page: URL?) {
        pageURL = page
        guard closable else { return }
        onVideo = videoID(page) != nil
        guard let id = videoID(page) else {
            // Left the video page: let pages play their own media again.
            if lastVideo != nil { web.setAllMediaPlaybackSuspended(false) }
            lastVideo = nil
            return
        }
        guard id != lastVideo else { return }
        if PlayerChoice.inApp {
            openPlayer(id)
        } else if lastVideo != nil {
            // Another video, left to the page's player: it must not stay suspended.
            web.setAllMediaPlaybackSuspended(false)
            lastVideo = nil
        }
    }

    private func openPlayer(_ id: String) {
        lastVideo = id
        loading = true
        Task {
            // Start where the page's player is, then stop it so the video isn't heard twice.
            let position = (try? await web.callAsyncJavaScript(
                "return document.querySelector('video')?.currentTime ?? 0", contentWorld: .page) as? Double) ?? 0
            await web.setAllMediaPlaybackSuspended(true)
            do {
                let playing = NowPlaying.shared.media.flatMap { $0.videoID == id && !$0.expired ? $0 : nil }
                let media = if let playing { playing } else { try await Downloader.stream(videoID: id) }
                guard lastVideo == id else {   // moved on while loading
                    // If another video is loading, the spinner and the suspension are its business.
                    if lastVideo == nil {
                        await web.setAllMediaPlaybackSuspended(false)
                        loading = false
                    }
                    return
                }
                NowPlaying.shared.play(media)
                if position > 3 { NowPlaying.shared.model?.seek(position) }
                showingPlayer = true
            } catch {
                // Live streams and some videos only work in the page's player.
                await web.setAllMediaPlaybackSuspended(false)
                notice = String(localized: "無法播放：\(error.localizedDescription)")
            }
            loading = false
        }
    }

    /// NotebookLM has no public API: copy the video link, then open it to paste as a source.
    private func sendToNotebook() {
        guard let page = web.url, page.path == "/watch" else { return notice = String(localized: "請先打開一部影片") }
        UIPasteboard.general.url = page
        openURL(URL(string: "https://notebooklm.google.com")!)
    }
}

private struct WebView: UIViewRepresentable {
    let web: WKWebView
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

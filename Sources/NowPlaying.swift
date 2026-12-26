import SwiftUI
import WebKit
import Combine

/// Whether tapping a YouTube video opens the app's player (usually 360p) or stays on the page's player.
enum PlayerChoice {
    static let key = "playInApp"
    #if targetEnvironment(macCatalyst)
    static let standard = false
    #else
    static let standard = true
    #endif
    static var inApp: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? standard }
}

/// The one player for the whole app. It keeps playing after its screen is closed.
@MainActor
final class NowPlaying: ObservableObject {
    static let shared = NowPlaying()
    @Published private(set) var media: Media?
    @Published private(set) var model: PlayerModel?

    func play(_ new: Media) {
        Browser.music.web.pauseAllMediaPlayback()
        // The same video again: carry on where it was.
        if let media, !media.expired, media.url == new.url || (new.videoID != nil && media.videoID == new.videoID) {
            model?.play()
            return
        }
        model?.stop()
        media = new
        model = PlayerModel(media: new)
        model?.play()
    }

    /// Replaces an address that has run out, and carries on from the same place.
    func renew() {
        guard let old = media, let model, let id = old.videoID else { return }
        let seconds = model.time
        Task {
            guard let new = try? await Downloader.stream(videoID: id), !new.expired, self.model === model else { return }
            play(new)
            self.model?.seek(seconds)
        }
    }

    /// Set when the player is left for the video's own page: that page carries on from here.
    @Published var resume: (videoID: String, seconds: Double)?

    /// Closes the player for good. Waits for the screen to leave first, so it doesn't blank.
    func leave() {
        guard let media, let model else { return }
        let seconds = model.time
        model.pause()
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard self.model === model else { return }
            stop()
            if let id = media.videoID { resume = (id, seconds) }
        }
    }

    func stop() {
        model?.stop()
        model = nil
        media = nil
    }
}

/// Pauses the app's player when a web page starts making sound, so only one thing is heard.
final class WebSound: NSObject, WKScriptMessageHandler {
    static let script = """
        document.addEventListener('playing', (e) => {
          if (!e.target.muted) webkit.messageHandlers.sound.postMessage('');
        }, true);
        """

    /// The page's full-screen button was tapped. A publisher, not a stored closure:
    /// a closure holding the screen would keep its web view alive for ever.
    let fullscreen = PassthroughSubject<Void, Never>()

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "fullscreen" { return fullscreen.send() }
        Task { @MainActor in NowPlaying.shared.model?.pause() }
    }
}

struct NowPlayingScreen: View {
    @ObservedObject private var now = NowPlaying.shared

    var body: some View {
        if let media = now.media, let model = now.model {
            PlayerScreen(media: media, model: model).id(media.id)
        }
    }
}

/// The small bar shown while something is playing. Tap it to return to the player.
struct MiniPlayerBar: View {
    @ObservedObject private var now = NowPlaying.shared
    @State private var expanded = false

    var body: some View {
        if let media = now.media, let model = now.model {
            MiniRow(media: media, model: model, expand: { expanded = true })
                .fullScreenCover(isPresented: $expanded) { NowPlayingScreen() }
        }
    }
}

private struct MiniRow: View {
    let media: Media
    @ObservedObject var model: PlayerModel
    let expand: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: expand) {
                Label(media.title, systemImage: "play.tv").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { model.togglePlay() } label: { Image(systemName: model.playing ? "pause.fill" : "play.fill") }
            Button { NowPlaying.shared.stop() } label: { Image(systemName: "xmark") }
        }
        .padding(12)
        .background(.bar)
    }
}

extension View {
    func miniPlayer() -> some View { safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayerBar() } }
}

import SwiftUI
import AVFoundation

@main
struct MyTubeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        // Lets audio keep playing when locked, muted or in the background.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}

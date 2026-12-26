import SwiftUI

enum Tab { case home, music, favorites, downloads }

final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab = Tab.home
}

struct RootView: View {
    @ObservedObject private var router = Router.shared

    var body: some View {
        // TabView keeps each tab alive, so music keeps playing while browsing elsewhere.
        TabView(selection: $router.tab) {
            HomeView()
                .tabItem { Label("首頁", systemImage: "house") }.tag(Tab.home)
            BrowserView(url: URL(string: "https://music.youtube.com")!, closable: false)
                .tabItem { Label("Music", systemImage: "music.note") }.tag(Tab.music)
            FavoritesView()
                .tabItem { Label("最愛", systemImage: "heart") }.tag(Tab.favorites)
            DownloadsView()
                .tabItem { Label("下載", systemImage: "arrow.down.circle") }.tag(Tab.downloads)
        }
        .tint(Theme.orange)
        .fontDesign(.rounded)
        .modifier(UpdateCheck())
        .modifier(SignatureWarning())
    }
}

// Long-press the app icon to jump straight to YouTube Music.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Orientation.allowed
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if options.shortcutItem?.type == "music" { Router.shared.tab = .music }
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        if item.type == "music" { Router.shared.tab = .music }
        completionHandler(item.type == "music")
    }
}

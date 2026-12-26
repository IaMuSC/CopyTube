import SwiftUI

struct Favorite: Codable, Identifiable {
    let url: URL
    let title: String
    var id: URL { url }
}

final class Favorites: ObservableObject {
    static let shared = Favorites()

    @Published var items: [Favorite] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: "favorites") }
    }

    private init() {
        items = UserDefaults.standard.data(forKey: "favorites")
            .flatMap { try? JSONDecoder().decode([Favorite].self, from: $0) } ?? []
    }

    private func videoID(_ url: URL?) -> String? {
        guard let url, url.path == "/watch" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
    }

    func contains(_ url: URL?) -> Bool {
        guard let id = videoID(url) else { return false }
        return items.contains { videoID($0.url) == id }
    }

    /// Adds the video, or removes it if it is already there. Returns false if the page is not a video.
    func toggle(url: URL?, title: String?) -> Bool {
        guard let url, let id = videoID(url) else { return false }
        if contains(url) {
            items.removeAll { videoID($0.url) == id }
        } else {
            items.insert(Favorite(url: url, title: title ?? url.absoluteString), at: 0)
        }
        return true
    }
}

struct FavoritesView: View {
    @ObservedObject private var favorites = Favorites.shared
    @State private var page: Page?

    var body: some View {
        NavigationStack {
            List {
                ForEach(favorites.items) { item in
                    Button(item.title) { page = Page(url: item.url) }
                }
                .onDelete { favorites.items.remove(atOffsets: $0) }
            }
            .overlay {
                if favorites.items.isEmpty {
                    ContentUnavailableView("還沒有收藏", systemImage: "heart",
                                           description: Text("打開影片後，從右側選單點「加入最愛」"))
                }
            }
            .navigationTitle("最愛")
        }
        .miniPlayer()
        .fullScreenCover(item: $page) { BrowserView(url: $0.url) }
    }
}

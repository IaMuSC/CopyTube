import SwiftUI

struct Page: Identifiable {
    let url: URL
    var series: String? = nil   // show this saved episode list on top
    var id: URL { url }
}

private struct Category: Identifiable {
    let name: LocalizedStringKey
    let id: String             // also remembers which ones were removed
    let icon: TileIcon
    let query: (Region) -> String
}

// Each category is a YouTube search. To add one, add a line here (and its words in Region.swift).
private let categories = [
    Category(name: "中文學習", id: "character.book.closed.fill.zh", icon: TileIcon(letter: "中", color: .red), query: \.learnChinese),
    Category(name: "日文學習", id: "character.book.closed.fill.ja", icon: TileIcon(letter: "あ", color: .pink), query: \.learnJapanese),
    Category(name: "英文學習", id: "e.circle.fill", icon: TileIcon(letter: "A", color: .blue), query: \.learnEnglish),
    Category(name: "韓文學習", id: "character.bubble.fill.ko", icon: TileIcon(letter: "한", color: .purple), query: \.learnKorean),
    Category(name: "新聞", id: "newspaper.fill", icon: TileIcon(symbol: "newspaper.fill", color: .brown), query: \.news),
    Category(name: "運動健身", id: "figure.run", icon: TileIcon(symbol: "figure.run", color: .green), query: \.fitness),
]

struct HomeView: View {
    @State private var query = ""
    @State private var page: Page?
    @AppStorage("blockShorts") private var blockShorts = false
    @AppStorage("subsHome") private var subsHome = true
    @AppStorage(PlayerChoice.key) private var playInApp = PlayerChoice.standard
    @AppStorage("region") private var region = Region.current
    @ObservedObject private var custom = CategoryStore.shared
    @State private var adding = false
    @State private var openingPlayer = false
    @State private var editing = false
    @AppStorage("hiddenCategories") private var hidden = ""   // ids of removed built-in ones
    private var gone: Set<String> { Set(hidden.split(separator: "\n").map(String.init)) }
    @State private var cartoons = false
    #if DEBUG
    @State private var testPlayer = false
    #endif

    var body: some View {
        NavigationStack {
        ScrollView {
            VStack(spacing: 24) {
                HStack(spacing: 10) {
                    Image("Mascot").resizable().frame(width: 52, height: 52).clipShape(Circle())
                        .accessibilityHidden(true)
                    Text(verbatim: "CopyTube").font(.largeTitle.bold())
                }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜尋 YouTube", text: $query)
                        .submitLabel(.search)
                        .onSubmit { search(query) }
                }
                .padding(12)
                .background(Theme.card, in: Capsule())
                .shadow(color: .black.opacity(0.07), radius: 6, y: 3)

                grid {
                    tile(Text(verbatim: "YouTube"), TileIcon(symbol: "play.rectangle.fill", color: .red)) { page = Page(url: URL(string: "https://m.youtube.com")!) }
                    tile(Text(verbatim: "Music"), TileIcon(symbol: "music.note", color: .indigo)) { Router.shared.tab = .music }
                    tile(Text("最愛"), TileIcon(symbol: "heart.fill", color: .pink)) { Router.shared.tab = .favorites }
                    tile(Text("下載"), TileIcon(symbol: "arrow.down.to.line", color: .blue)) { Router.shared.tab = .downloads }
                    tile(Text("播放器"), TileIcon(symbol: "play.tv.fill", color: .teal)) { openingPlayer = true }
                }
                HStack {
                    Text("分類").font(.headline)
                    Spacer()
                    if !gone.isEmpty && editing { Button("恢復預設分類") { hidden = "" } }
                    Button(editing ? "完成" : "編輯") { editing.toggle() }
                }
                grid {
                    if !gone.contains("cartoons") {
                        removable(Text("卡通"), TileIcon(symbol: "tv.fill", color: Theme.orange), remove: { hide("cartoons") }) { cartoons = true }
                    }
                    ForEach(categories.filter { !gone.contains($0.id) }) { category in
                        removable(Text(category.name), category.icon, remove: { hide(category.id) }) {
                            search(category.query(region))
                        }
                    }
                    ForEach(custom.items) { category in
                        removable(Text(verbatim: category.name), TileIcon(symbol: category.icon, color: .teal),
                                  remove: { custom.items.removeAll { $0.id == category.id } }) {
                            search(category.query)
                        }
                    }
                    tile(Text("新增分類"), TileIcon(symbol: "plus", color: .gray)) { adding = true }
                }
                Picker(selection: $region) {
                    ForEach(Region.allCases) { Text(verbatim: $0.name).tag($0) }
                } label: { Label("內容地區", systemImage: "globe") }
                .pickerStyle(.navigationLink)
                Toggle(isOn: $playInApp) { Label("點影片直接用內建播放器", systemImage: "play.tv") }
                Toggle(isOn: $subsHome) { Label("首頁顯示訂閱新片（需登入）", systemImage: "bell.badge.fill") }
                Toggle(isOn: $blockShorts) { Label("封鎖 Shorts", systemImage: "nosign") }
                VStack(spacing: 10) {
                    Text("分享學習用，請支持購買 YouTube Premium").font(.footnote).foregroundStyle(.secondary)
                    Link(destination: URL(string: "https://www.youtube.com/premium")!) {
                        Label("YouTube Premium", systemImage: "play.rectangle.fill")
                    }
                    Link(destination: URL(string: "https://www.genesis.org.tw/")!) {
                        Label("公益捐款：創世基金會", systemImage: "heart.circle.fill")
                    }
                }
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        }
        #if DEBUG
        .fullScreenCover(isPresented: $testPlayer) { NowPlayingScreen() }
        .onAppear { if let path = ProcessInfo.processInfo.environment["MYTUBE_FILE"] {
            NowPlaying.shared.play(Media(url: URL(fileURLWithPath: path), title: "test")); testPlayer = true } }
        .onAppear { if let test = ProcessInfo.processInfo.environment["MYTUBE_URL"], let url = URL(string: test) { page = Page(url: url) } }
        #endif
        // The playing video if there is one, otherwise the list to pick from.
        .fullScreenCover(isPresented: $openingPlayer) {
            if NowPlaying.shared.media != nil { NowPlayingScreen() } else { DownloadsView(closable: true) }
        }
        .sheet(isPresented: $adding) { AddCategoryView() }
        .sheet(isPresented: $cartoons) {
            CartoonView(pick: { show in cartoons = false; search(show + " " + region.dubbed) },
                        openSaved: { name in cartoons = false; search(name, series: name) })
        }
        .fullScreenCover(item: $page) { BrowserView(url: $0.url, series: $0.series) }
        .miniPlayer()
    }

    private func search(_ text: String, series: String? = nil) {
        var parts = URLComponents(string: "https://m.youtube.com/results")!
        parts.queryItems = [URLQueryItem(name: "search_query", value: text)]
        if !text.isEmpty, let url = parts.url { page = Page(url: url, series: series) }
    }

    private func hide(_ id: String) { hidden += id + "\n" }

    /// A category tile: delete it with the red badge while editing, or by long press.
    private func removable(_ title: Text, _ icon: TileIcon,
                           remove: @escaping () -> Void, open: @escaping () -> Void) -> some View {
        tile(title, icon) { if !editing { open() } }
            .contextMenu { Button("刪除分類", systemImage: "trash", role: .destructive, action: remove) }
            .overlay(alignment: .topTrailing) {
                if editing {
                    Button(action: remove) {
                        Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.white, .red)
                    }
                    .padding(4)
                }
            }
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12, content: content)
    }

    private func tile(_ title: Text, _ icon: TileIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) { Tile(title: title, icon: icon) }
            .buttonStyle(PressStyle())
    }
}

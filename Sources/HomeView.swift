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
    @State private var aiSettings = false
    @AppStorage("autoUpdate") private var autoUpdate = true
    @AppStorage("categoryOrder") private var order = ""     // ids, one per line, as dragged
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
                if editing { Text("拖曳分類可以調整順序").font(.caption).foregroundStyle(.secondary) }
                grid {
                    ForEach(entries) { entry in
                        if editing {
                            removable(entry)
                                .draggable(entry.id) { Tile(title: entry.title, icon: entry.icon).frame(width: 110) }
                                .dropDestination(for: String.self) { dropped, _ in
                                    guard let moved = dropped.first else { return false }
                                    withAnimation { move(moved, to: entry.id) }
                                    return true
                                }
                        } else {
                            tile(entry.title, entry.icon, action: entry.open)
                                .contextMenu { Button("刪除分類", systemImage: "trash", role: .destructive, action: entry.remove) }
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
                Button { aiSettings = true } label: { Label("AI 翻譯設定", systemImage: "sparkles") }
                Toggle(isOn: $autoUpdate) { Label("自動檢查更新", systemImage: "arrow.triangle.2.circlepath") }
                Button { Task { await Updater.shared.check(byHand: true) } } label: {
                    Label("檢查更新（目前 \(Updater.shared.installed)）", systemImage: "arrow.down.app")
                }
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
        .sheet(isPresented: $aiSettings) { AISettingsView() }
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

    private struct Entry: Identifiable {
        let id: String
        let title: Text
        let icon: TileIcon
        let open: () -> Void
        let remove: () -> Void
    }

    /// Every category on show, in the dragged order; ones never dragged keep their place at the end.
    private var entries: [Entry] {
        var all: [Entry] = []
        if !gone.contains("cartoons") {
            all.append(Entry(id: "cartoons", title: Text("卡通"), icon: TileIcon(symbol: "tv.fill", color: Theme.orange),
                             open: { cartoons = true }, remove: { hide("cartoons") }))
        }
        all += categories.filter { !gone.contains($0.id) }.map { category in
            Entry(id: category.id, title: Text(category.name), icon: category.icon,
                  open: { search(category.query(region)) }, remove: { hide(category.id) })
        }
        all += custom.items.map { category in
            Entry(id: category.id.uuidString, title: Text(verbatim: category.name),
                  icon: TileIcon(symbol: category.icon, color: .teal),
                  open: { search(category.query) }, remove: { custom.items.removeAll { $0.id == category.id } })
        }
        let saved = order.split(separator: "\n").map(String.init)
        return all.enumerated().sorted {
            (saved.firstIndex(of: $0.element.id) ?? saved.count, $0.offset)
                < (saved.firstIndex(of: $1.element.id) ?? saved.count, $1.offset)
        }.map(\.element)
    }

    private func move(_ id: String, to target: String) {
        var ids = entries.map(\.id)
        guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target), from != to else { return }
        ids.insert(ids.remove(at: from), at: to)
        order = ids.joined(separator: "\n")
    }

    /// A tile in editing mode, with the red delete badge.
    private func removable(_ entry: Entry) -> some View {
        Tile(title: entry.title, icon: entry.icon)
            .overlay(alignment: .topTrailing) {
                Button(action: entry.remove) {
                    Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.white, .red)
                }
                .padding(4)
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

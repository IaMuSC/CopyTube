import SwiftUI
import UniformTypeIdentifiers

/// Plays files from any folder in the Files app. The choice is remembered.
struct FolderView: View {
    @State private var folder: URL?
    @State private var files: [URL] = []
    @State private var choosing = false
    @State private var showingPlayer = false

    var body: some View {
        List {
            ForEach(files, id: \.self) { file in
                Button(file.lastPathComponent) {
                    NowPlaying.shared.play(Media(url: file, title: file.lastPathComponent))
                    showingPlayer = true
                }
            }
        }
        .overlay {
            if files.isEmpty {
                ContentUnavailableView("沒有可播放的檔案", systemImage: "folder",
                                       description: Text("支援 mp4、mov、m4v、m4a、mp3。同名的 .srt 會當字幕。"))
            }
        }
        .navigationTitle(folder?.lastPathComponent ?? "資料夾")
        .toolbar { Button("選擇資料夾", systemImage: "folder.badge.plus") { choosing = true } }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            open(url)
            UserDefaults.standard.set(try? url.bookmarkData(), forKey: "folder")
        }
        .onAppear {
            var stale = false
            if folder == nil, let data = UserDefaults.standard.data(forKey: "folder"),
               let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) { open(url) }
        }
        .fullScreenCover(isPresented: $showingPlayer) { NowPlayingScreen() }
    }

    private func open(_ url: URL) {
        folder?.stopAccessingSecurityScopedResource()
        _ = url.startAccessingSecurityScopedResource()
        folder = url
        let all = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        files = all.filter { ["mp4", "mov", "m4v", "m4a", "mp3"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

import SwiftUI

struct VideoID: Identifiable {
    let id: String
}

/// Choose quality and number of channels, then start.
struct DownloadSheet: View {
    let videoID: String
    @Environment(\.dismiss) private var dismiss
    @AppStorage("channels") private var channels = 4
    @State private var info: VideoInfo?
    @State private var error: String?
    @State private var audioOnly = false
    @State private var video = 0
    @State private var audio = 0
    @State private var started = false
    @State private var asking = false

    @ObservedObject private var library = Library.shared

    private func start(_ info: VideoInfo) {
        library.download(info, video: audioOnly ? nil : info.videos[video], audio: info.audios[audio], channels: channels)
        started = true
    }

    var body: some View {
        NavigationStack {
            Form {
                if started {
                    // Cancelling also empties the list, so look for the file itself.
                    if library.jobs.isEmpty && library.files.contains(where: { $0.lastPathComponent.contains("[\(videoID)]") }) {
                        Label("下載完成，請到「下載」查看", systemImage: "checkmark.circle")
                    }
                    JobRows()
                } else if let info {
                    Section { Text(info.title) }
                    Picker("類型", selection: $audioOnly) {
                        Text("影片").tag(false)
                        Text("只要音樂").tag(true)
                    }.pickerStyle(.segmented)
                    if !audioOnly {
                        Picker("畫質", selection: $video) {
                            ForEach(info.videos.indices, id: \.self) { i in
                                Text("\(info.videos[i].videoResolution ?? 0)p").tag(i)
                            }
                        }
                    }
                    Picker("音質", selection: $audio) {
                        ForEach(info.audios.indices, id: \.self) { i in
                            Text("\(Downloader.kbps(info.audios[i])) kbps").tag(i)
                        }
                    }
                    Picker("下載通道", selection: $channels) {
                        ForEach([2, 4, 5, 6, 8], id: \.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                    Button("開始下載") {
                        if library.has(videoID) { asking = true } else { start(info) }
                    }
                    .disabled(info.audios.isEmpty || (!audioOnly && info.videos.isEmpty))
                } else if let error {
                    Text(error).foregroundStyle(.red)
                } else {
                    HStack { ProgressView(); Text("讀取可用畫質…") }
                }
                NavigationLink { DownloadsView() } label: { Label("已下載的影片", systemImage: "play.square.stack") }
            }
            .navigationTitle("下載")
            .toolbar { Button(started ? "關閉" : "取消") { dismiss() } }
            .alert("這部影片已經下載過或正在下載", isPresented: $asking) {
                Button("取消", role: .cancel) { dismiss() }
                Button("仍要下載") { if let info { start(info) } }
            }
        }
        .task {
            do { info = try await Downloader.info(videoID: videoID) }
            catch { self.error = String(localized: "讀取失敗：\(error.localizedDescription)") }
        }
    }
}

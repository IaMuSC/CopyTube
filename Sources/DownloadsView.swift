import SwiftUI

/// Downloads in progress, with cancel and retry. Used in the list and in the download sheet.
struct JobRows: View {
    @ObservedObject private var library = Library.shared

    var body: some View {
        ForEach(library.jobs) { job in
            VStack(alignment: .leading, spacing: 6) {
                Text(job.title).lineLimit(2)
                Text(verbatim: job.height.map { "\($0)p · \(job.kbps) kbps" } ?? "\(job.kbps) kbps")
                    .font(.caption).foregroundStyle(.secondary)
                if let error = job.error {
                    Text("下載失敗：\(error)").font(.caption).foregroundStyle(.red)
                    HStack(spacing: 20) {
                        Button("重試", systemImage: "arrow.clockwise") { library.retry(job) }
                        Button("移除", systemImage: "trash", role: .destructive) { library.cancel(job) }
                    }
                } else {
                    HStack {
                        if job.running {
                            // One bar per download channel.
                            HStack(spacing: 3) {
                                ForEach(job.segments.indices, id: \.self) { i in
                                    ProgressView(value: min(job.segments[i], 1))
                                }
                            }
                            Text(verbatim: "\(Int(job.progress * 100))%").font(.caption.monospacedDigit())
                        } else {
                            Label("候選中", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                        }
                        Button("取消", systemImage: "xmark.circle.fill", role: .destructive) { library.cancel(job) }
                            .labelStyle(.iconOnly)
                    }
                }
            }
            .buttonStyle(.borderless)
        }
    }
}

struct DownloadsView: View {
    var closable = false
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = Library.shared
    @State private var showingPlayer = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    #if targetEnvironment(macCatalyst)
                    Button("在 Finder 中顯示下載資料夾", systemImage: "folder.fill") {
                        UIApplication.shared.open(library.folder)
                    }
                    #endif
                    NavigationLink { FolderView() } label: { Label("播放其他資料夾", systemImage: "folder") }
                }
                if !library.jobs.isEmpty {
                    Section("下載中") {
                        Text("請讓 App 保持開啟").font(.caption).foregroundStyle(.secondary)
                        JobRows()
                    }
                }
                Section("已下載") {
                    if library.files.isEmpty { Text("還沒有下載的檔案").foregroundStyle(.secondary) }
                    ForEach(library.files, id: \.self) { file in
                        Button {
                            NowPlaying.shared.play(Media(url: file, title: file.deletingPathExtension().lastPathComponent))
                            showingPlayer = true
                        } label: {
                            Label(file.deletingPathExtension().lastPathComponent,
                                  systemImage: file.pathExtension == "m4a" ? "music.note" : "film")
                        }
                    }
                    .onDelete(perform: library.delete)
                }
            }
            .navigationTitle("下載")
            .toolbar { if closable { Button("關閉") { dismiss() } } }
        }
        .onAppear { library.reload() }
        .fullScreenCover(isPresented: $showingPlayer) { NowPlayingScreen() }
        .miniPlayer()
    }
}

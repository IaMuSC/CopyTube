import Foundation
import YouTubeKit

/// One download, from start until it finishes, fails or is cancelled.
struct DownloadJob: Identifiable {
    let id = UUID()
    let videoID: String
    let title: String
    let height: Int?          // nil: audio only
    let kbps: Int
    let channels: Int
    var segments: [Double] = []
    var running = false
    var error: String?
    var progress: Double { segments.isEmpty ? 0 : segments.reduce(0, +) / Double(segments.count) }
}

@MainActor
final class Library: ObservableObject {
    static let shared = Library()

    // On the Mac "Documents" is the person's own folder: use a subfolder, so the list
    // (and its delete) only ever touches this app's downloads.
    #if targetEnvironment(macCatalyst)
    let folder: URL = {
        let url = URL.documentsDirectory.appendingPathComponent("CopyTube")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    #else
    let folder = URL.documentsDirectory
    #endif

    @Published var files: [URL] = []
    @Published var jobs: [DownloadJob] = []
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var known: [UUID: VideoInfo] = [:]

    func reload() {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        files = all.filter { ["mp4", "m4a"].contains($0.pathExtension) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Already downloading, or already on disk.
    func has(_ videoID: String) -> Bool {
        reload()
        return jobs.contains { $0.videoID == videoID && $0.error == nil }
            || files.contains { $0.lastPathComponent.contains("[\(videoID)]") }
    }

    func download(_ info: VideoInfo, video: YouTubeKit.Stream?, audio: YouTubeKit.Stream, channels: Int) {
        let job = DownloadJob(videoID: info.id, title: info.title, height: video?.videoResolution,
                              kbps: Downloader.kbps(audio), channels: channels)
        jobs.append(job)
        known[job.id] = info
        startNext()
    }

    /// Stream addresses expire, so a retry asks for them again.
    func retry(_ job: DownloadJob) {
        update(job.id) { $0.error = nil; $0.segments = [] }
        known[job.id] = nil
        startNext()
    }

    func cancel(_ job: DownloadJob) {
        tasks[job.id]?.cancel()
        tasks[job.id] = nil
        known[job.id] = nil
        jobs.removeAll { $0.id == job.id }
        startNext()
    }

    /// One video at a time; the others wait their turn in order.
    private func startNext() {
        guard !jobs.contains(where: \.running),
              let job = jobs.first(where: { $0.error == nil }) else { return }
        update(job.id) { $0.running = true; $0.segments = Array(repeating: 0, count: job.channels) }
        let ready = known[job.id]
        tasks[job.id] = Task {
            do {
                let info: VideoInfo
                if let ready { info = ready } else { info = try await Downloader.info(videoID: job.videoID) }
                let video = job.height.flatMap { height in info.videos.first { $0.videoResolution == height } }
                guard let audio = info.audios.first(where: { Downloader.kbps($0) == job.kbps }) ?? info.audios.first,
                      job.height == nil || video != nil else { throw URLError(.resourceUnavailable) }
                let saved = try await Downloader.download(info, video: video, audio: audio, channels: job.channels,
                                                  into: folder) { value in
                    Task { @MainActor in self.update(job.id) { $0.segments = value } }
                }
                jobs.removeAll { $0.id == job.id }
                saveSubtitles(of: job.videoID, for: saved)
            } catch {
                // A cancelled job is already gone from the list, so this changes nothing for it.
                update(job.id) { $0.error = error.localizedDescription; $0.running = false }
            }
            reload()
            startNext()
        }
    }

    /// YouTube's subtitles go next to the file, so they are there offline. Not waited for.
    private func saveSubtitles(of videoID: String, for media: URL) {
        Task {
            let lines = await Captions.load(videoID: videoID)
            guard !lines.isEmpty, FileManager.default.fileExists(atPath: media.path) else { return }
            Transcript.save(lines, for: media)
            Transcript.export(lines, for: media)
        }
    }

    private func update(_ id: UUID, _ change: (inout DownloadJob) -> Void) {
        if let index = jobs.firstIndex(where: { $0.id == id }) { change(&jobs[index]) }
    }

    func delete(_ offsets: IndexSet) {
        for i in offsets {
            try? FileManager.default.removeItem(at: files[i])
            for extra in [Transcript.file(for: files[i])] + Transcript.files(for: files[i]) {
                try? FileManager.default.removeItem(at: extra)
            }
        }
        reload()
    }
}

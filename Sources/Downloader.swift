import AVFoundation
import VideoToolbox
import YouTubeKit

/// The choices available for one video.
struct VideoInfo {
    let id: String
    let title: String
    let videos: [YouTubeKit.Stream]   // one per resolution, best first
    let audios: [YouTubeKit.Stream]   // one per bitrate, best first
}

enum Downloader {
    static func info(videoID: String) async throws -> VideoInfo {
        // .local: stream addresses are worked out on this device, not sent to a third-party server.
        let youtube = YouTube(videoID: videoID, methods: [.local])
        let streams = try await youtube.streams

        // YouTube offers above 1080p only as VP9 or AV1. AVFoundation can't put VP9 in an mp4,
        // so 2K/4K is offered only on devices that decode AV1 in hardware.
        let av1 = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
        var videos: [Int: YouTubeKit.Stream] = [:]
        for stream in streams where stream.includesVideoTrack && !stream.includesAudioTrack {
            guard let height = stream.videoResolution, let codec = stream.videoCodec else { continue }
            switch codec {
            case .avc1: videos[height] = stream                                  // preferred
            case .av1 where av1: if videos[height] == nil { videos[height] = stream }
            default: break
            }
        }

        var audios: [Int: YouTubeKit.Stream] = [:]
        for stream in streams.filterAudioOnly() where stream.fileExtension == .m4a {
            audios[kbps(stream)] = stream
        }

        let title = try? await youtube.metadata?.title
        return VideoInfo(id: videoID, title: title ?? videoID,
                         videos: videos.sorted { $0.key > $1.key }.map(\.value),
                         audios: audios.sorted { $0.key > $1.key }.map(\.value))
    }

    /// What to play online: the adaptive stream, or the single 360p file if a video has none.
    static func stream(videoID: String) async throws -> Media {
        // It now and then fails once; without it there is only 360p and no choices.
        for _ in 1...2 {
            if let streaming = try? await Streaming.load(videoID: videoID) {
                return Media(url: streaming.master, title: streaming.title, videoID: videoID, streaming: streaming)
            }
        }
        let youtube = YouTube(videoID: videoID, methods: [.local])
        let streams = try await youtube.streams
        guard let stream = streams.filterVideoAndAudio().filter({ $0.isNativelyPlayable }).highestResolutionStream()
        else { throw URLError(.resourceUnavailable) }
        try await stream.waitUntilAvailable()
        let title = try? await youtube.metadata?.title
        return Media(url: stream.url, title: title ?? videoID, videoID: videoID)
    }

    static func kbps(_ stream: YouTubeKit.Stream) -> Int {
        (stream.averageBitrate ?? stream.bitrate ?? 0) / 1000
    }

    /// Downloads the chosen streams and merges them. Pass `video: nil` for audio only.
    static func download(_ info: VideoInfo, video: YouTubeKit.Stream?, audio: YouTubeKit.Stream,
                         channels: Int, into folder: URL,
                         progress: @escaping @Sendable ([Double]) -> Void) async throws -> URL {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        var parts: [(url: URL, file: URL, size: Int)] = []
        for (stream, name) in [(video, "video.mp4"), (Optional(audio), "audio.m4a")] {
            guard let stream else { continue }
            try await stream.waitUntilAvailable()
            parts.append((stream.url, work.appendingPathComponent(name), try await size(of: stream.url)))
        }
        // Every file is cut into `channels` segments; segment i of all files makes up bar i.
        let bars = Bars(count: channels, sizes: parts.map(\.size), report: progress)
        for part in parts {
            try await fetch(part.url, size: part.size, channels: channels, to: part.file, bars: bars)
        }

        let name = info.title.components(separatedBy: CharacterSet(charactersIn: "/:")).joined(separator: " ")
        // The ID and quality keep different downloads apart.
        var label = "\(kbps(audio))k"
        if let height = video?.videoResolution { label = "\(height)p " + label }
        let output = folder.appendingPathComponent(
            "\(name.prefix(60)) [\(info.id)] \(label).\(video == nil ? "m4a" : "mp4")")
        try? FileManager.default.removeItem(at: output)
        try await merge(video: video == nil ? nil : parts.first?.file, audio: parts.last!.file,
                        length: length(of: audio.url), to: output)
        return output
    }

    // MARK: - Parallel download

    private static func range(_ url: URL, _ bytes: ClosedRange<Int>) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue("bytes=\(bytes.lowerBound)-\(bytes.upperBound)", forHTTPHeaderField: "Range")
        var last: Error = URLError(.badServerResponse)
        for _ in 1...3 {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 206 { return (data, http) }
                last = URLError(.badServerResponse)
            } catch { last = error }
            try Task.checkCancellation()
        }
        throw last
    }

    private static func size(of url: URL) async throws -> Int {
        let (_, response) = try await range(url, 0...0)
        guard let total = response.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last,
              let size = Int(total) else { throw URLError(.badServerResponse) }
        return size
    }

    /// Where segment `index` of `count` starts and ends.
    static func segment(_ index: Int, of count: Int, size: Int) -> Range<Int> {
        (size * index / count)..<(size * (index + 1) / count)
    }

    /// Fetches all segments at once, each in 4 MB pieces (YouTube slows down single large requests).
    private static func fetch(_ url: URL, size: Int, channels: Int, to file: URL, bars: Bars) async throws {
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let writer = try Writer(file)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<channels {
                group.addTask {
                    let span = segment(index, of: channels, size: size)
                    var start = span.lowerBound
                    while start < span.upperBound {
                        let end = min(start + 4_000_000, span.upperBound) - 1
                        let (data, _) = try await range(url, start...end)
                        guard data.count == end - start + 1 else { throw URLError(.cannotDecodeContentData) }
                        try await writer.write(data, at: start)
                        await bars.add(data.count, to: index)
                        start = end + 1
                    }
                }
            }
            try await group.waitForAll()
        }
        try await writer.close()
    }

    private actor Writer {
        let handle: FileHandle
        init(_ file: URL) throws { handle = try FileHandle(forWritingTo: file) }
        func write(_ data: Data, at offset: Int) throws {
            try handle.seek(toOffset: UInt64(offset))
            try handle.write(contentsOf: data)
        }
        func close() throws { try handle.close() }
    }

    private actor Bars {
        private var done: [Int]
        private let totals: [Int]
        private let report: @Sendable ([Double]) -> Void

        init(count: Int, sizes: [Int], report: @escaping @Sendable ([Double]) -> Void) {
            done = Array(repeating: 0, count: count)
            totals = (0..<count).map { index in sizes.reduce(0) { $0 + Downloader.segment(index, of: count, size: $1).count } }
            self.report = report
        }

        func add(_ bytes: Int, to index: Int) {
            done[index] += bytes
            report(done.indices.map { Double(done[$0]) / Double(max(totals[$0], 1)) })
        }
    }

    // MARK: - Merge

    /// The real length in seconds, from the stream address. AVFoundation reads some of
    /// YouTube's audio files as twice as long as they are.
    private static func length(of url: URL) -> CMTime {
        let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "dur" }?.value.flatMap(Double.init)
        return value.map { CMTime(seconds: $0, preferredTimescale: 1000) } ?? .positiveInfinity
    }

    private static func merge(video: URL?, audio: URL, length: CMTime, to output: URL) async throws {
        let composition = AVMutableComposition()
        for (source, type) in [(video, AVMediaType.video), (Optional(audio), AVMediaType.audio)] {
            guard let source else { continue }
            let asset = AVURLAsset(url: source)
            guard let track = try await asset.loadTracks(withMediaType: type).first,
                  let target = composition.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw URLError(.cannotDecodeContentData) }
            var span = try await track.load(.timeRange)
            span.duration = CMTimeMinimum(span.duration, length)
            try target.insertTimeRange(span, of: track, at: .zero)
        }
        // Passthrough copies the data without re-encoding, so quality is unchanged.
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)
        else { throw URLError(.cannotDecodeContentData) }
        try await export.export(to: output, as: video == nil ? .m4a : .mp4)
    }
}

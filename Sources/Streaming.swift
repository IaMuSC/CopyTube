import AVFoundation
import VideoToolbox
import YouTubeKit

/// Online playback. YouTube's adaptive (HLS) address carries every resolution:
/// played as it is, the player follows the network speed; with one resolution picked,
/// the list is trimmed to that one before the player sees it.
struct Streaming {
    let title: String
    let master: URL
    let heights: [Int]          // best first
    private let playlist: String

    static func load(videoID: String) async throws -> Streaming {
        let youtube = YouTube(videoID: videoID, methods: [.local])
        guard let master = try await youtube.livestreams.first(where: { $0.streamType == .hls })?.url
        else { throw URLError(.resourceUnavailable) }
        let text = String(decoding: try await URLSession.shared.data(from: master).0, as: UTF8.self)
        let title = try? await youtube.metadata?.title
        return Streaming(title: title ?? videoID, master: master, heights: heights(in: text), playlist: text)
    }

    /// 2K and 4K come only as VP9, so they are listed only where the chip can decode it.
    static func heights(in playlist: String) -> [Int] {
        if #available(iOS 26.2, macCatalyst 26.2, macOS 11.0, *) { VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_VP9) }
        let vp9 = VTIsHardwareDecodeSupported(kCMVideoCodecType_VP9)
        return Set(playlist.components(separatedBy: "\n").compactMap { line -> Int? in
            guard let height = height(of: line), vp9 || line.contains("avc1") else { return nil }
            return height
        }).sorted(by: >)
    }

    private static func height(of line: String) -> Int? {
        guard line.hasPrefix("#EXT-X-STREAM-INF"),
              let match = line.firstMatch(of: #/RESOLUTION=(\d+)x(\d+)/#),
              let width = Int(match.1), let height = Int(match.2) else { return nil }
        return min(width, height)     // an upright video is named by its narrow side too
    }

    /// The playlist with only one resolution left (H.264 when there is a choice).
    static func trimmed(_ playlist: String, to wanted: Int) -> String {
        let lines = playlist.components(separatedBy: "\n")
        let h264 = lines.contains { height(of: $0) == wanted && $0.contains("avc1") }
        var result: [String] = []
        var skipAddress = false
        for line in lines {
            if skipAddress { skipAddress = false; continue }
            if line.hasPrefix("#EXT-X-STREAM-INF"),
               height(of: line) != wanted || (h264 && !line.contains("avc1")) {
                skipAddress = true          // its address is on the next line
                continue
            }
            result.append(line)
        }
        return result.joined(separator: "\n")
    }

    /// `height` 0 means automatic.
    func item(height: Int) -> (AVPlayerItem, AVAssetResourceLoaderDelegate?) {
        guard height > 0, let chosen = heights.first(where: { $0 <= height }) ?? heights.last else {
            return (AVPlayerItem(url: master), nil)
        }
        // A made-up scheme makes the player ask us for the list.
        let asset = AVURLAsset(url: URL(string: "copytube://playlist.m3u8")!)
        let loader = PlaylistLoader(Data(Self.trimmed(playlist, to: chosen).utf8))
        asset.resourceLoader.setDelegate(loader, queue: .main)
        return (AVPlayerItem(asset: asset), loader)
    }
}

private final class PlaylistLoader: NSObject, AVAssetResourceLoaderDelegate {
    let data: Data
    init(_ data: Data) { self.data = data }

    func resourceLoader(_ loader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        guard request.request.url?.scheme == "copytube" else { return false }
        request.contentInformationRequest?.contentType = "public.m3u-playlist"
        request.contentInformationRequest?.contentLength = Int64(data.count)
        request.contentInformationRequest?.isByteRangeAccessSupported = true
        if let wanted = request.dataRequest {
            let from = Int(wanted.requestedOffset)
            let to = min(data.count, from + wanted.requestedLength)
            if from < to { wanted.respond(with: data[from..<to]) }
        }
        request.finishLoading()
        return true
    }
}

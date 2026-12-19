import AVFoundation
import Foundation

enum StorageBucket: String, CaseIterable, Sendable {
    case screenshots = "Screenshots"
    case videos = "Videos"
    case files = "Files"
}

struct StoredItem: Equatable, Sendable {
    let url: URL
    let bucket: StorageBucket
    let date: Date
    let fileSize: Int
    let supportsLegacyScreenshot: Bool
    var filename: String { url.lastPathComponent }

    var videoDuration: TimeInterval? {
        get async {
            guard bucket == .videos,
                  let duration = try? await AVURLAsset(url: url).load(.duration),
                  duration.seconds.isFinite, duration.seconds >= 0 else { return nil }
            return duration.seconds
        }
    }
}

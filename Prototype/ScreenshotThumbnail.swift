import AppKit
import AVFoundation
import ImageIO

enum ScreenshotThumbnail {
    static func image(for url: URL, pixelLimit: Int) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelLimit
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    @MainActor
    static func preview(for item: StoredItem, pixelLimit: Int) async -> NSImage? {
        guard pixelLimit > 0, !Task.isCancelled else { return nil }
        switch item.bucket {
        case .screenshots:
            if let thumbnail = image(for: item.url, pixelLimit: pixelLimit) { return thumbnail }
        case .videos:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: item.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: pixelLimit, height: pixelLimit)
            let frame = try? await generator.image(at: .zero).image
            guard !Task.isCancelled else { return nil }
            if let frame {
                return NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height))
            }
        case .files:
            break
        }
        return NSWorkspace.shared.icon(forFile: item.url.path)
    }
}

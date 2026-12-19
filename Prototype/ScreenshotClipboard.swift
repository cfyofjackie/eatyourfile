import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ScreenshotClipboard {
    static func imageData(from pasteboard: NSPasteboard) -> Data? {
        for item in pasteboard.pasteboardItems ?? [] {
            let imageTypes = item.types.filter { UTType($0.rawValue)?.conforms(to: .image) == true }
            let orderedTypes = imageTypes.filter { $0 == .png } + imageTypes.filter { $0 != .png }
            for type in orderedTypes {
                if let data = item.data(forType: type),
                   NSImage(data: data)?.isValid == true {
                    return data
                }
            }
        }
        return nil
    }

    static func copyImage(at url: URL, to pasteboard: NSPasteboard) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) else { return false }

        let item = NSPasteboardItem()
        if type as String == UTType.png.identifier, let png = try? Data(contentsOf: url) {
            guard item.setData(png, forType: .png) else { return false }
        } else {
            guard let tiff = NSImage(contentsOf: url)?.tiffRepresentation,
                  item.setData(tiff, forType: .tiff) else { return false }
            if let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                item.setData(png, forType: .png)
            }
        }

        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    static func copyFile(at url: URL, to pasteboard: NSPasteboard) -> Bool {
        copyFiles([url], to: pasteboard)
    }

    static func copyFiles(_ urls: [URL], to pasteboard: NSPasteboard) -> Bool {
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(existing.map { $0 as NSURL })
    }
}

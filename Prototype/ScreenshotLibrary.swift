import Foundation
import Darwin
import ImageIO
import UniformTypeIdentifiers

struct ScreenshotLibrary {
    static let defaultRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("EatYourScreenshot Prototype", isDirectory: true)

    let root: URL
    var directory: URL { directory(for: .screenshots) }
    private let manager = FileManager.default
    private let names = DateFormatter()
    private static let storeLock = NSLock()
    private static let knownVideoTypes: [UTType] = [.mpeg4Movie, .quickTimeMovie, .avi, .mpeg, .appleProtectedMPEG4Video, .mpeg2Video]
    private static let knownImageTypes: [UTType] = [
        .png, .jpeg, .tiff, .gif, .bmp, .heic, .heif, .webP, .ico, .icns, .svg
    ]
    private let fileKeys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .creationDateKey, .fileSizeKey, .isHiddenKey]

    init(root: URL = Self.defaultRoot) {
        self.root = root
        names.locale = Locale(identifier: "en_US_POSIX")
        names.dateFormat = "yyyy-MM-dd HH.mm.ss"
    }

    func directory(for bucket: StorageBucket) -> URL {
        root.appendingPathComponent(bucket.rawValue, isDirectory: true)
    }

    func ensureDirectory(for bucket: StorageBucket = .screenshots) throws {
        try Self.checkDirectory(root, create: true)
        try Self.checkDirectory(directory(for: bucket), create: true)
    }

    func incomingDirectory(_ folder: URL, create: Bool = false) throws {
        let components = try Self.pathComponents(folder)
        let rootComponents = try Self.pathComponents(root)
        let relative = components.dropFirst(rootComponents.count)
        guard components.starts(with: rootComponents), relative.count == 2,
              relative.first == ".incoming", UUID(uuidString: components.last ?? "") != nil else {
            throw Self.invalidPath(folder)
        }
        try Self.checkDirectory(root, create: create)
        try Self.checkDirectory(folder, create: create)
    }

    func checkIncomingFile(_ file: URL, in folder: URL, allowMissing: Bool = false) throws {
        try incomingDirectory(folder)
        try Self.checkChildFile(file, in: folder, allowMissing: allowMissing)
    }

    func checkStoredFile(_ file: URL, in bucket: StorageBucket, allowMissing: Bool = false) throws {
        let parent = file.deletingLastPathComponent()
        let parentComponents = try Self.pathComponents(parent)
        let rootComponents = try Self.pathComponents(root)
        let relative = parentComponents.dropFirst(rootComponents.count)
        guard parentComponents.starts(with: rootComponents), relative.count == 1,
              let folder = relative.first,
              folder == bucket.rawValue || (bucket == .screenshots && UUID(uuidString: folder) != nil) else {
            throw Self.invalidPath(file)
        }
        try Self.checkDirectory(root)
        try Self.checkDirectory(parent)
        try Self.checkChildFile(file, in: parent, allowMissing: allowMissing)
    }

    static func checkRegularFile(_ file: URL) throws {
        _ = try pathComponents(file)
        let parent = file.deletingLastPathComponent()
        try checkDirectory(parent)
        try checkChildFile(file, in: parent)
    }

    private static func invalidPath(_ url: URL) -> CocoaError {
        CocoaError(.fileReadInvalidFileName, userInfo: [NSURLErrorKey: url])
    }

    private static let temporaryDirectoryAliases: Set<String> = ["tmp", "var"]

    private static func pathComponents(_ url: URL, normalizeSystemAliases: Bool = true) throws -> [String] {
        let path = url.path
        let components = path.split(separator: "/").map(String.init)
        guard url.isFileURL, path.hasPrefix("/"), !path.utf8.contains(0),
              !components.contains("."), !components.contains("..") else { throw invalidPath(url) }
        // Directory listings can return /private/tmp even when opened through /tmp.
        if normalizeSystemAliases, let first = components.first, temporaryDirectoryAliases.contains(first) {
            return ["private"] + components
        }
        return components
    }

    // lstat checks the entry itself, including dangling links, without cached URL metadata.
    private static func fileKind(at url: URL) throws -> mode_t? {
        var info = stat()
        let result = url.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { return EINVAL }
            return lstat(path, &info) == 0 ? 0 : errno
        }
        if result == ENOENT { return nil }
        guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: result) ?? .EIO) }
        return info.st_mode & S_IFMT
    }

    private static func checkDirectory(_ directory: URL, create: Bool = false) throws {
        let components = try pathComponents(directory, normalizeSystemAliases: false)
        let manager = FileManager.default
        var current = URL(fileURLWithPath: "/", isDirectory: true)
        for (index, component) in components.enumerated() {
            current.appendPathComponent(component, isDirectory: true)
            let kind = try fileKind(at: current)
            if kind == S_IFDIR { continue }
            // macOS exposes its temporary directories via these fixed system aliases.
            if index == 0, components.count > 1, kind == S_IFLNK, temporaryDirectoryAliases.contains(component),
               let target = try? manager.destinationOfSymbolicLink(atPath: current.path),
               target == "private/\(component)" || target == "/private/\(component)" {
                try checkDirectory(URL(fileURLWithPath: "/private/\(component)", isDirectory: true))
                continue
            }
            if kind == nil, create {
                do {
                    try manager.createDirectory(at: current, withIntermediateDirectories: false)
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    // Another importer may have created the directory.
                }
                if try fileKind(at: current) == S_IFDIR { continue }
            }
            throw invalidPath(current)
        }
    }

    private static func checkChildFile(_ file: URL, in folder: URL, allowMissing: Bool = false) throws {
        let components = try pathComponents(file)
        let parent = try pathComponents(folder)
        guard components.count == parent.count + 1, components.starts(with: parent) else {
            throw invalidPath(file)
        }
        let kind = try fileKind(at: file)
        guard kind == S_IFREG || (kind == nil && allowMissing) else { throw invalidPath(file) }
    }

    func prepare() throws {
        try ensureDirectory()
        for item in legacyScreenshots().sorted(by: { $0.date < $1.date }) {
            _ = try store(item.url, at: item.date)
        }
    }

    func prepareStorage() throws {
        try prepare()
        for bucket in [StorageBucket.videos, .files] {
            try ensureDirectory(for: bucket)
        }
    }

    func store(_ file: URL, at time: Date = Date()) throws -> URL {
        try Self.checkRegularFile(file)
        guard let ext = imageType(of: file)?.preferredFilenameExtension else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try move(file, to: .screenshots, base: "截图 " + names.string(from: time), extension: ext)
    }

    /// Moves an importer-owned staged file into its bucket.
    func storeItem(_ file: URL, at time: Date = Date()) throws -> StoredItem {
        try Self.checkRegularFile(file)
        let values = try file.resourceValues(forKeys: fileKeys)

        let legacyExtension = imageType(of: file)?.preferredFilenameExtension
        let type = declaredType(of: file)
        let bucket: StorageBucket
        let destination: URL
        let date: Date
        if let ext = legacyExtension {
            bucket = .screenshots
            let timestamp = names.string(from: time)
            date = names.date(from: timestamp) ?? time
            destination = try move(file, to: bucket, base: "截图 " + timestamp, extension: ext)
        } else {
            if matches(type, extension: file.pathExtension, conformingTo: [.image], known: Self.knownImageTypes) {
                bucket = .screenshots
            } else if matches(type, extension: file.pathExtension, conformingTo: [.movie, .video], known: Self.knownVideoTypes) {
                bucket = .videos
            } else {
                bucket = .files
            }
            date = time
            try manager.setAttributes([.creationDate: time], ofItemAtPath: file.path)
            destination = try move(file, to: bucket, base: file.deletingPathExtension().lastPathComponent,
                                   extension: file.pathExtension)
        }
        return StoredItem(url: destination, bucket: bucket, date: date, fileSize: values.fileSize ?? 0,
                          supportsLegacyScreenshot: legacyExtension != nil)
    }

    private func move(_ file: URL, to bucket: StorageBucket, base: String, extension ext: String) throws -> URL {
        Self.storeLock.lock()
        defer { Self.storeLock.unlock() }
        try ensureDirectory(for: bucket)
        let folder = directory(for: bucket)
        let existing = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let reserved = Set(existing.map {
            bucket == .screenshots ? $0.deletingPathExtension().lastPathComponent : $0.lastPathComponent
        }.map { $0.lowercased() })
        var suffix = 1
        while true {
            let stem = suffix == 1 ? base : "\(base) (\(suffix))"
            let filename = ext.isEmpty ? stem : "\(stem).\(ext)"
            let key = bucket == .screenshots ? stem : filename
            if !reserved.contains(key.lowercased()) {
                guard !filename.contains("/") else { throw Self.invalidPath(file) }
                let destination = folder.appendingPathComponent(filename, isDirectory: false)
                do {
                    try checkStoredFile(destination, in: bucket, allowMissing: true)
                    try Self.checkRegularFile(file)
                    try manager.moveItem(at: file, to: destination)
                    return destination
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    // An external writer may have claimed this name after the scan.
                }
            }
            suffix += 1
        }
    }

    func screenshots() -> [URL] { items(in: .screenshots).filter(\.supportsLegacyScreenshot).map(\.url) }

    func items(in bucket: StorageBucket) -> [StoredItem] {
        guard (try? Self.checkDirectory(root)) != nil else { return [] }
        let stored = scan(directory(for: bucket), bucket: bucket)
        let legacy = bucket == .screenshots ? legacyScreenshots() : []
        return (stored + legacy).sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            let order = $0.url.deletingPathExtension().lastPathComponent.localizedStandardCompare(
                $1.url.deletingPathExtension().lastPathComponent
            )
            return order == .orderedSame ? $0.url.path < $1.url.path : order == .orderedDescending
        }
    }

    private func legacyScreenshots() -> [StoredItem] {
        guard (try? Self.checkDirectory(root)) != nil else { return [] }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .creationDateKey]
        let folders = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys),
                                                        options: [.skipsHiddenFiles])) ?? []
        return folders.flatMap { folder -> [StoredItem] in
            guard UUID(uuidString: folder.lastPathComponent) != nil,
                  let values = try? folder.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink != true else { return [] }
            return scan(folder, bucket: .screenshots, legacyOnly: true, legacyDate: values.creationDate)
        }
    }

    private func scan(_ folder: URL, bucket: StorageBucket, legacyOnly: Bool = false,
                      legacyDate: Date? = nil) -> [StoredItem] {
        guard (try? Self.checkDirectory(folder)) != nil else { return [] }
        let files = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(fileKeys),
                                                      options: legacyOnly ? [.skipsHiddenFiles] : [])) ?? []
        return files.compactMap { file in
            guard (try? Self.checkChildFile(file, in: folder)) != nil,
                  let values = try? file.resourceValues(forKeys: fileKeys) else { return nil }
            let isLegacy = bucket == .screenshots && values.isHidden != true && imageType(of: file) != nil
            if !isLegacy, bucket == .screenshots {
                guard !legacyOnly, matches(declaredType(of: file), extension: file.pathExtension,
                                           conformingTo: [.image], known: Self.knownImageTypes) else { return nil }
            }
            let name = file.deletingPathExtension().lastPathComponent
            let timestamp = isLegacy && !legacyOnly && name.hasPrefix("截图 ")
                ? names.date(from: String(name.dropFirst(3).prefix(19))) : nil
            return StoredItem(url: file, bucket: bucket,
                              date: legacyDate ?? timestamp ?? values.creationDate ?? .distantPast,
                              fileSize: values.fileSize ?? 0, supportsLegacyScreenshot: isLegacy)
        }
    }

    private func declaredType(of file: URL) -> UTType? {
        (try? file.resourceValues(forKeys: [.contentTypeKey]).contentType) ?? UTType(filenameExtension: file.pathExtension)
    }

    private func matches(_ type: UTType?, extension ext: String,
                         conformingTo parents: [UTType], known: [UTType]) -> Bool {
        if let type, parents.contains(where: { type.conforms(to: $0) }) { return true }
        // Launch Services can return only a dynamic type in a restricted process.
        return known.contains {
            $0 == type || $0.preferredFilenameExtension == ext.lowercased() ||
                $0.tags[.filenameExtension]?.contains(ext.lowercased()) == true
        }
    }

    private func imageType(of file: URL) -> UTType? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let identifier = CGImageSourceGetType(source),
              let type = UTType(identifier as String),
              type.conforms(to: .image) || Self.knownImageTypes.contains(type),
              CGImageSourceGetCount(source) > 0 else { return nil }
        return type
    }
}

import Foundation

struct ScreenshotCollection {
    private struct TrashedItem {
        let item: StoredItem
        let trashedURL: URL
    }

    private let library: ScreenshotLibrary
    private let trashItem: (URL) throws -> URL?
    private var pendingRestore: [TrashedItem] = []
    private var migrationFailed = false
    private var buckets: [StorageBucket: [StoredItem]] = [:]
    private(set) var screenshots: [URL] = []
    private(set) var latestImportedBucket: StorageBucket?

    var counts: [StorageBucket: Int] {
        Dictionary(uniqueKeysWithValues: StorageBucket.allCases.map { ($0, items(in: $0).count) })
    }

    var nonemptyBuckets: [StorageBucket] { StorageBucket.allCases.filter { !items(in: $0).isEmpty } }

    var preferredBucket: StorageBucket? {
        if let latestImportedBucket, !items(in: latestImportedBucket).isEmpty { return latestImportedBucket }
        return nonemptyBuckets.first
    }

    var canUndoTrash: Bool { pendingRestore.contains { $0.item.supportsLegacyScreenshot } }

    init(library: ScreenshotLibrary,
         trashItem: @escaping (URL) throws -> URL? = { url in
             var trashed: NSURL?
             try FileManager.default.trashItem(at: url, resultingItemURL: &trashed)
             return trashed as URL?
         }) {
        self.library = library
        self.trashItem = trashItem
    }

    func items(in bucket: StorageBucket) -> [StoredItem] { buckets[bucket] ?? [] }

    mutating func prepare() {
        do {
            try library.prepare()
            migrationFailed = false
        } catch {
            migrationFailed = true
        }
        reload()
    }

    mutating func reload() {
        for bucket in StorageBucket.allCases { buckets[bucket] = library.items(in: bucket) }
        screenshots = items(in: .screenshots).filter(\.supportsLegacyScreenshot).map(\.url)
    }

    mutating func didImport(_ screenshot: URL) {
        guard (try? library.checkStoredFile(screenshot, in: .screenshots)) != nil else { return }
        let size = (try? screenshot.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let item = StoredItem(url: screenshot, bucket: .screenshots, date: Date(), fileSize: size,
                              supportsLegacyScreenshot: true)
        didImport([item])
    }

    /// Pass successful imports in order. The last one determines the preferred bucket.
    mutating func didImport(_ items: [StoredItem]) {
        for item in items {
            guard (try? library.checkStoredFile(item.url, in: item.bucket)) != nil else { continue }
            buckets[item.bucket, default: []].removeAll { $0.url == item.url }
            buckets[item.bucket, default: []].insert(item, at: 0)
            if item.supportsLegacyScreenshot {
                screenshots.removeAll { $0 == item.url }
                screenshots.insert(item.url, at: 0)
            }
            latestImportedBucket = item.bucket
        }
    }

    mutating func directoryForReveal(in bucket: StorageBucket = .screenshots) throws -> URL {
        if bucket == .screenshots, migrationFailed {
            try library.prepare()
            migrationFailed = false
        }
        try library.ensureDirectory(for: bucket)
        return library.directory(for: bucket)
    }

    func canRestoreTrash(in bucket: StorageBucket? = nil) -> Bool {
        pendingRestore.contains { bucket == nil || $0.item.bucket == bucket }
    }

    mutating func moveToTrash(_ screenshot: URL) throws -> Bool {
        guard screenshots.contains(screenshot) else { return false }
        _ = try trashItems(at: [screenshot])[0].get()
        return true
    }

    /// Returns one outcome per distinct URL. Any successes replace the previous undo operation.
    mutating func trashItems(at urls: [URL]) -> [Result<URL, Error>] {
        let stored = Dictionary(StorageBucket.allCases.flatMap { items(in: $0) }.map { ($0.url, $0) },
                                uniquingKeysWith: { first, _ in first })
        var seen: Set<URL> = []
        var removed: [TrashedItem] = []
        let results = urls.filter { seen.insert($0).inserted }.map { url in
            Result<URL, Error> {
                guard let item = stored[url] else {
                    throw CocoaError(.fileNoSuchFile, userInfo: [NSURLErrorKey: url])
                }
                try library.checkStoredFile(url, in: item.bucket)
                if let trashed = try trashItem(url) {
                    removed.append(TrashedItem(item: item, trashedURL: trashed))
                }
                buckets[item.bucket]?.removeAll { $0.url == url }
                screenshots.removeAll { $0 == url }
                return url
            }
        }
        if results.contains(where: { (try? $0.get()) != nil }) { pendingRestore = removed }
        return results
    }

    mutating func trashItems(in bucket: StorageBucket) -> [Result<URL, Error>] {
        trashItems(at: items(in: bucket).map(\.url))
    }

    mutating func undoTrash() throws -> URL? {
        guard let record = pendingRestore.first(where: { $0.item.supportsLegacyScreenshot }) else { return nil }
        return try restore([record])[0].get()
    }

    /// Restore collisions leave the pending entry available for a retry.
    mutating func restoreTrash(in bucket: StorageBucket? = nil) -> [Result<URL, Error>] {
        restore(pendingRestore.filter { bucket == nil || $0.item.bucket == bucket })
    }

    private mutating func restore(_ records: [TrashedItem]) -> [Result<URL, Error>] {
        let results = records.map { record in
            Result<URL, Error> {
                try library.checkStoredFile(record.item.url, in: record.item.bucket, allowMissing: true)
                try ScreenshotLibrary.checkRegularFile(record.trashedURL)
                try FileManager.default.moveItem(at: record.trashedURL, to: record.item.url)
                pendingRestore.removeAll { $0.item.url == record.item.url }
                return record.item.url
            }
        }
        if results.contains(where: { (try? $0.get()) != nil }) { reload() }
        return results
    }
}

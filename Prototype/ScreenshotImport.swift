import AppKit

final class ScreenshotImport {
    enum DropSource {
        case promise(NSFilePromiseReceiver)
        case file(URL)
        case image(Data)
    }

    struct StagedFile {
        fileprivate let url: URL
        fileprivate let folder: URL
    }

    static var draggedTypes: [NSPasteboard.PasteboardType] {
        let promiseTypes = NSFilePromiseReceiver.readableDraggedTypes.map(NSPasteboard.PasteboardType.init(rawValue:))
        return promiseTypes + [.fileURL, .png, .tiff]
    }

    private let library: ScreenshotLibrary
    private let manager = FileManager.default

    init(library: ScreenshotLibrary) {
        self.library = library
    }

    func dropSource(from board: NSPasteboard) -> DropSource? {
        if let promise = board.readObjects(forClasses: [NSFilePromiseReceiver.self])?.first as? NSFilePromiseReceiver {
            return .promise(promise)
        }
        if let file = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.first as? URL,
           NSImage(contentsOf: file)?.isValid == true {
            return .file(file)
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = board.data(forType: type), NSImage(data: data)?.isValid == true {
                return .image(data)
            }
        }
        return nil
    }

    func makeIncomingFolder() throws -> URL {
        let folder = library.root.appendingPathComponent(".incoming", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try library.incomingDirectory(folder, create: true)
        return folder
    }

    func receive(_ promise: NSFilePromiseReceiver, in folder: URL,
                 completion: @escaping (Result<StagedFile, Error>) -> Void) {
        receiveFiles(promise, in: folder, consume: { index, result in
            guard index == 0 else { return }
            let staged = result.flatMap { url in Result { try self.stage(url) } }
            DispatchQueue.main.async { completion(staged) }
        }, finished: {})
    }

    /// Imports each local file independently, preserving input order and the source files.
    func importFiles(_ files: [URL]) -> [Result<StoredItem, Error>] {
        files.map { file in Result { try self.finishItem(self.stage(file)) } }
    }

    /// AppKit chooses one representation per pasteboard item in the supplied class order.
    func dropSources(from board: NSPasteboard) -> [DropSource] {
        let objects = board.readObjects(forClasses: [NSFilePromiseReceiver.self, NSURL.self],
                                        options: [.urlReadingFileURLsOnly: true]) ?? []
        let sources: [DropSource] = objects.compactMap { object in
            if let promise = object as? NSFilePromiseReceiver { return .promise(promise) }
            if let url = object as? URL { return .file(url) }
            return nil
        }
        if sources.isEmpty, case .image(let data) = dropSource(from: board) {
            return [.image(data)]
        }
        return sources
    }

    @MainActor
    func importDrop(from board: NSPasteboard) async -> [Result<StoredItem, Error>] {
        await importSources(dropSources(from: board))
    }

    /// Initiates all file promises synchronously before returning so AppKit's drag session remains active.
    func importSources(_ sources: [DropSource], timeout: TimeInterval = 10,
                       completion: @escaping ([Result<StoredItem, Error>]) -> Void) {
        guard !sources.isEmpty else {
            DispatchQueue.main.async { completion([]) }
            return
        }
        var slots = Array(repeating: [Result<StoredItem, Error>](), count: sources.count)
        var pendingPromises = 0
        var promiseFolder: URL?
        var completed = false

        let finishIfReady: () -> Void = {
            guard !completed, pendingPromises == 0 else { return }
            completed = true
            if let folder = promiseFolder { self.removeIncomingFolder(folder) }
            completion(slots.flatMap { $0 })
        }

        for (index, source) in sources.enumerated() {
            switch source {
            case .promise(let promise):
                do {
                    // AppKit requires a shared destination for promises from a single drag,
                    // and receivePromisedFiles must be called synchronously inside performDragOperation.
                    let folder: URL
                    if let promiseFolder {
                        folder = promiseFolder
                        try library.incomingDirectory(folder)
                    } else {
                        folder = try makeIncomingFolder()
                        promiseFolder = folder
                    }
                    pendingPromises += 1
                    var promiseResults: [Result<StoredItem, Error>] = []
                    receiveFiles(promise, in: folder, removeFolderOnFinish: false, timeout: timeout, consume: { _, result in
                        // Copy while AppKit's coordinated read is active.
                        promiseResults.append(result.flatMap { url in Result { try self.finishItem(self.stage(url)) } })
                    }, finished: {
                        let captured = promiseResults
                        DispatchQueue.main.async {
                            slots[index] = captured.isEmpty ? [.failure(CocoaError(.fileReadUnknown))] : captured
                            pendingPromises -= 1
                            finishIfReady()
                        }
                    })
                } catch {
                    slots[index] = [.failure(error)]
                }
            case .file(let url):
                slots[index] = importFiles([url])
            case .image(let data):
                slots[index] = [Result { try finishItem(stage(data)) }]
            }
        }

        if pendingPromises == 0 {
            DispatchQueue.main.async { finishIfReady() }
        }
    }

    @MainActor
    func importSources(_ sources: [DropSource]) async -> [Result<StoredItem, Error>] {
        await withCheckedContinuation { continuation in
            importSources(sources) { results in
                continuation.resume(returning: results)
            }
        }
    }

    // State belongs to the serial callback queue once AppKit has populated fileNames.
    private final class PromiseProgress {
        var expected = 1
        var received = 0
        var finished = false
    }

    private func receiveFiles(_ promise: NSFilePromiseReceiver, in folder: URL,
                              removeFolderOnFinish: Bool = true,
                              timeout: TimeInterval = 10,
                              consume: @escaping (Int, Result<URL, Error>) -> Void,
                              finished: @escaping () -> Void) {
        do {
            try library.incomingDirectory(folder)
        } catch {
            consume(0, .failure(error))
            finished()
            return
        }
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.isSuspended = true
        let progress = PromiseProgress()
        let completeOnce = {
            guard !progress.finished else { return }
            progress.finished = true
            if removeFolderOnFinish { self.removeIncomingFolder(folder) }
            finished()
        }
        promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { url, error in
            guard !progress.finished else { return }
            let result = Result<URL, Error> {
                if let error { throw error }
                try self.library.checkIncomingFile(url, in: folder)
                return url
            }
            consume(progress.received, result)
            progress.received += 1
            if progress.received >= progress.expected {
                // Wait for the last coordinated callback to return before finishing or removing its destination.
                queue.addOperation { completeOnce() }
            }
        }
        // fileTypes lists supported UTIs for the promise (often > 1 for a single screenshot), not file count.
        progress.expected = max(1, promise.fileNames.count)
        queue.isSuspended = false

        if timeout > 0 {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                queue.addOperation {
                    guard !progress.finished else { return }
                    if progress.received == 0 {
                        consume(0, .failure(CocoaError(.fileReadUnknown)))
                    }
                    completeOnce()
                }
            }
        }
    }

    func stage(_ source: URL) throws -> StagedFile {
        guard source.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw CocoaError(.fileReadInvalidFileName, userInfo: [NSURLErrorKey: source])
        }
        return try stage(named: source.lastPathComponent) { try manager.copyItem(at: source, to: $0) }
    }

    func stage(_ data: Data) throws -> StagedFile {
        try stage(named: "Image") { try data.write(to: $0, options: .atomic) }
    }

    private func stage(named filename: String, write: (URL) throws -> Void) throws -> StagedFile {
        let folder = try makeIncomingFolder()
        let file = folder.appendingPathComponent(filename, isDirectory: false)
        do {
            try library.checkIncomingFile(file, in: folder, allowMissing: true)
            try write(file)
            return StagedFile(url: file, folder: folder)
        } catch {
            removeIncomingFolder(folder)
            throw error
        }
    }

    func finish(_ staged: StagedFile) throws -> URL {
        try finish(staged) { try library.store($0) }
    }

    func finishItem(_ staged: StagedFile) throws -> StoredItem {
        try finish(staged) { try library.storeItem($0) }
    }

    private func finish<T>(_ staged: StagedFile, store: (URL) throws -> T) throws -> T {
        defer { removeIncomingFolder(staged.folder) }
        try library.checkIncomingFile(staged.url, in: staged.folder)
        return try store(staged.url)
    }

    private func removeIncomingFolder(_ folder: URL) {
        guard (try? library.incomingDirectory(folder)) != nil else { return }
        try? manager.removeItem(at: folder)
    }
}

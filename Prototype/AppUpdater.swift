import AppKit
import Foundation

struct SemanticVersion: Comparable, Equatable, Hashable {
    let major: Int
    let minor: Int
    let patch: Int

    init?(string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        let core = cleaned.split(separator: "-", maxSplits: 1).first.map(String.init) ?? cleaned
        let parts = core.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty, parts.count <= 3 else { return nil }
        major = parts[0]
        minor = parts.count > 1 ? parts[1] : 0
        patch = parts.count > 2 ? parts[2] : 0
    }

    var displayString: String { "v\(major).\(minor).\(patch)" }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

struct UpdateRelease: Equatable {
    let tagName: String
    let version: SemanticVersion
    let htmlURL: URL
    let zipAssetURL: URL?
    let notes: String
}

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate
    case available(UpdateRelease)
    case downloading(UpdateRelease, progress: Double)
    case readyToRestart(UpdateRelease, stagedAppURL: URL)
    case failed(String)

    var activeRelease: UpdateRelease? {
        switch self {
        case .available(let release),
             .downloading(let release, _),
             .readyToRestart(let release, _):
            return release
        default:
            return nil
        }
    }

    var hasActionableUpdate: Bool {
        switch self {
        case .available, .downloading, .readyToRestart:
            return true
        default:
            return false
        }
    }
}

private struct GitHubReleaseResponse: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let htmlURL: URL
    let body: String?
    let draft: Bool?
    let prerelease: Bool?
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case body
        case draft
        case prerelease
        case assets
    }
}

@MainActor final class AppUpdater: NSObject, ObservableObject {
    static let defaultReleasesPage = URL(string: "https://github.com/cfyofjackie/eatyourfile/releases/latest")!
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/cfyofjackie/eatyourfile/releases/latest")!
    private static let executableName = "EatYourFile"
    private static let fallbackVersion = "0.1.2"

    @Published private(set) var state: UpdateState = .idle
    @Published private(set) var lastCheckedAt: Date?

    var onUpdateDiscovered: ((UpdateRelease) -> Void)?
    var onUpdateReadyToRestart: ((UpdateRelease) -> Void)?

    private var periodicTimer: Timer?
    private var initialCheckTask: Task<Void, Never>?
    private var activeCheckTask: Task<Void, Never>?
    private var simulationTask: Task<Void, Never>?
    private var downloadSession: URLSession?
    private var downloadTask: URLSessionDownloadTask?
    private var downloadingRelease: UpdateRelease?
    private var dismissedTagsThisSession: Set<String> = []
    private var simulatedMode = false

    var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? Self.fallbackVersion
    }

    var currentVersion: SemanticVersion {
        SemanticVersion(string: currentVersionString) ?? SemanticVersion(string: Self.fallbackVersion)!
    }

    var isSimulated: Bool { simulatedMode }

    var canInstallInPlace: Bool {
        if simulatedMode { return true }
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else { return false }
        let parent = appURL.deletingLastPathComponent()
        return FileManager.default.isWritableFile(atPath: parent.path)
            && !appURL.path.hasPrefix("/Volumes/")
    }

    deinit {
        periodicTimer?.invalidate()
        initialCheckTask?.cancel()
        activeCheckTask?.cancel()
        simulationTask?.cancel()
        downloadSession?.invalidateAndCancel()
    }

    func startAutomaticChecks() {
        stop()
        if CommandLine.arguments.contains("--simulate-update") {
            simulatedMode = true
            initialCheckTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled, let self else { return }
                let nextVersion = SemanticVersion(string: "\(self.currentVersion.major).\(self.currentVersion.minor + 1).0")!
                let fakeRelease = UpdateRelease(
                    tagName: nextVersion.displayString,
                    version: nextVersion,
                    htmlURL: Self.defaultReleasesPage,
                    zipAssetURL: Self.defaultReleasesPage,
                    notes: "模拟更新演示版本"
                )
                self.lastCheckedAt = Date()
                self.state = .available(fakeRelease)
                self.onUpdateDiscovered?(fakeRelease)
            }
            return
        }

        initialCheckTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.checkForUpdates(userInitiated: false)
        }
        periodicTimer = Timer.scheduledTimer(withTimeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForUpdates(userInitiated: false) }
        }
    }

    func stop() {
        periodicTimer?.invalidate()
        periodicTimer = nil
        initialCheckTask?.cancel()
        initialCheckTask = nil
        activeCheckTask?.cancel()
        activeCheckTask = nil
        simulationTask?.cancel()
        simulationTask = nil
        downloadTask?.cancel()
        downloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
    }

    func dismissPromptForCurrentRelease() {
        if let release = state.activeRelease {
            dismissedTagsThisSession.insert(release.tagName)
        }
    }

    func openReleasePage() {
        let url = state.activeRelease?.htmlURL ?? Self.defaultReleasesPage
        NSWorkspace.shared.open(url)
    }

    func checkForUpdates(userInitiated: Bool) {
        if case .downloading = state { return }
        if case .readyToRestart(let release, _) = state {
            if userInitiated { onUpdateReadyToRestart?(release) }
            return
        }
        if simulatedMode {
            let nextVersion = SemanticVersion(string: "\(currentVersion.major).\(currentVersion.minor + 1).0")!
            let fakeRelease = UpdateRelease(
                tagName: nextVersion.displayString,
                version: nextVersion,
                htmlURL: Self.defaultReleasesPage,
                zipAssetURL: Self.defaultReleasesPage,
                notes: "模拟更新演示版本"
            )
            lastCheckedAt = Date()
            state = .available(fakeRelease)
            if userInitiated || !dismissedTagsThisSession.contains(fakeRelease.tagName) {
                onUpdateDiscovered?(fakeRelease)
            }
            return
        }

        activeCheckTask?.cancel()
        if userInitiated { state = .checking }

        activeCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                var request = URLRequest(url: Self.latestReleaseAPI)
                request.timeoutInterval = 12
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("EatYourFile/\(self.currentVersionString)", forHTTPHeaderField: "User-Agent")

                let (data, response) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled else { return }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    if userInitiated { self.state = .failed("暂时连不上 GitHub，请稍后再试。") }
                    return
                }
                let decoded = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
                self.lastCheckedAt = Date()
                guard decoded.draft != true, decoded.prerelease != true,
                      let remoteVersion = SemanticVersion(string: decoded.tagName) else {
                    if userInitiated { self.state = .upToDate }
                    return
                }
                guard remoteVersion > self.currentVersion else {
                    self.state = .upToDate
                    return
                }
                let zipAsset = decoded.assets.first(where: { $0.name.lowercased().hasSuffix("-macos.zip") })
                    ?? decoded.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
                let release = UpdateRelease(
                    tagName: decoded.tagName,
                    version: remoteVersion,
                    htmlURL: decoded.htmlURL,
                    zipAssetURL: zipAsset?.browserDownloadURL,
                    notes: decoded.body ?? ""
                )
                self.state = .available(release)
                if userInitiated || !self.dismissedTagsThisSession.contains(release.tagName) {
                    self.onUpdateDiscovered?(release)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if userInitiated {
                    self.state = .failed("检查更新失败，请检查网络连接。")
                }
            }
        }
    }

    func downloadUpdate() {
        guard case .available(let release) = state else { return }
        if simulatedMode {
            simulationTask?.cancel()
            state = .downloading(release, progress: 0.05)
            simulationTask = Task { @MainActor [weak self] in
                for step in 1...10 {
                    try? await Task.sleep(nanoseconds: 140_000_000)
                    guard !Task.isCancelled, let self else { return }
                    self.state = .downloading(release, progress: Double(step) / 10.0)
                }
                guard !Task.isCancelled, let self else { return }
                self.state = .readyToRestart(release, stagedAppURL: Bundle.main.bundleURL)
                self.onUpdateReadyToRestart?(release)
            }
            return
        }

        guard canInstallInPlace, let zipURL = release.zipAssetURL else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        downloadingRelease = release
        state = .downloading(release, progress: 0)
        downloadSession?.invalidateAndCancel()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        downloadSession = session
        var request = URLRequest(url: zipURL)
        request.setValue("EatYourFile/\(currentVersionString)", forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: request)
        downloadTask = task
        task.resume()
    }

    func restartToUpdate() {
        guard case .readyToRestart(let release, let stagedAppURL) = state else { return }
        if simulatedMode {
            state = .upToDate
            return
        }
        guard canInstallInPlace else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        let targetAppURL = Bundle.main.bundleURL
        let pid = ProcessInfo.processInfo.processIdentifier
        let stagingRoot = stagedAppURL.deletingLastPathComponent()
        let scriptURL = stagingRoot.appendingPathComponent("apply-update.sh")
        let backupURL = stagingRoot.appendingPathComponent("EatYourFile-backup.app")

        let script = """
        #!/bin/sh
        PID=\(pid)
        TARGET=\(Self.shellQuote(targetAppURL.path))
        STAGED=\(Self.shellQuote(stagedAppURL.path))
        BACKUP=\(Self.shellQuote(backupURL.path))
        ROOT=\(Self.shellQuote(stagingRoot.path))

        COUNT=0
        while kill -0 "$PID" 2>/dev/null; do
            sleep 0.2
            COUNT=$((COUNT + 1))
            if [ "$COUNT" -ge 50 ]; then
                break
            fi
        done

        rm -rf "$BACKUP"
        if mv "$TARGET" "$BACKUP"; then
            if /usr/bin/ditto "$STAGED" "$TARGET"; then
                /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
                rm -rf "$BACKUP"
            else
                rm -rf "$TARGET"
                mv "$BACKUP" "$TARGET"
            fi
        fi

        /usr/bin/open -n "$TARGET"
        rm -rf "$ROOT"
        """

        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", "/usr/bin/nohup /bin/sh \(Self.shellQuote(scriptURL.path)) >/dev/null 2>&1 &"]
            try process.run()
            NSApp.terminate(nil)
        } catch {
            state = .failed("无法启动更新替换，请前往 GitHub 手动下载。")
        }
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func stageDownloadedArchive(at tempFileURL: URL, for release: UpdateRelease) {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory
            .appendingPathComponent("EatYourFileUpdate-\(release.tagName)-\(UUID().uuidString)", isDirectory: true)
        let zipDest = rootDir.appendingPathComponent("update.zip")
        let extractDir = rootDir.appendingPathComponent("extracted", isDirectory: true)

        do {
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
            try fm.moveItem(at: tempFileURL, to: zipDest)

            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-xk", zipDest.path, extractDir.path]
            try unzip.run()
            unzip.waitUntilExit()
            guard unzip.terminationStatus == 0 else {
                throw NSError(domain: "AppUpdater", code: 1)
            }

            guard let appURL = Self.findAppBundle(in: extractDir) else {
                throw NSError(domain: "AppUpdater", code: 2)
            }

            try? fm.removeItem(at: zipDest)
            state = .readyToRestart(release, stagedAppURL: appURL)
            onUpdateReadyToRestart?(release)
        } catch {
            try? fm.removeItem(at: rootDir)
            state = .failed("安装包解压失败，请前往下载页手动更新。")
        }
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        for case let url as URL in enumerator {
            if url.pathExtension == "app" {
                let executable = url.appendingPathComponent("Contents/MacOS/\(executableName)")
                if fm.fileExists(atPath: executable.path) {
                    return url
                }
            }
        }
        return nil
    }
}

extension AppUpdater: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        Task { @MainActor [weak self] in
            guard let self, let release = self.downloadingRelease else { return }
            self.state = .downloading(release, progress: progress)
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Move out of URLSession's ephemeral location before returning from the delegate callback.
        let preserved = FileManager.default.temporaryDirectory
            .appendingPathComponent("EatYourFileDownload-\(UUID().uuidString).zip")
        do {
            try FileManager.default.moveItem(at: location, to: preserved)
        } catch {
            Task { @MainActor [weak self] in
                self?.state = .failed("保存更新包失败，请重试。")
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self, let release = self.downloadingRelease else {
                try? FileManager.default.removeItem(at: preserved)
                return
            }
            self.downloadingRelease = nil
            self.stageDownloadedArchive(at: preserved, for: release)
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.downloadingRelease = nil
            self.state = .failed("下载更新失败，请检查网络或前往下载页。")
        }
    }
}

import AppKit
import SwiftUI

private let canvas = NSRect(x: 0, y: 0, width: 240, height: 250)

private func animationFrames(named name: String, count: Int) -> [NSImage] {
    let url = Bundle.main.url(forResource: name, withExtension: "png")!
    let atlas = NSImage(contentsOf: url)!
    var rect = NSRect(origin: .zero, size: atlas.size)
    let pixels = atlas.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    let width = pixels.width / 8
    let height = pixels.height / ((count + 7) / 8)
    return (0..<count).map { index in
        let frame = pixels.cropping(to: CGRect(x: (index % 8) * width, y: (index / 8) * height,
                                               width: width, height: height))!
        return NSImage(cgImage: frame, size: canvas.size)
    }
}

private enum FeedingAnimation {
    static let lastOpeningFrame = 48
    static let firstBiteFrame = 49
    static let frameRate = 24.0
    static let biteDelay = 0.19
    static let settleHold: TimeInterval = 0.15
    static let settleFade: TimeInterval = 0.28
    static let frames = animationFrames(named: "feeding", count: 74)
}

private enum RetrievalAnimation {
    static let frames = animationFrames(named: "retrieval", count: 42)
    static let returnFrames = animationFrames(named: "retrieval-return", count: 24)
    static let frameRate = 30.0
    static let returnFrameRate = 36.0
    static let returnDuration: TimeInterval = 0.24
}

private enum IdleFrames {
    static let nod = animationFrames(named: "idle-nod", count: IdleAnimation.nod.frameCount)
    static let apron = animationFrames(named: "idle-apron", count: IdleAnimation.apron.frameCount)
    static let tilt = animationFrames(named: "idle-tilt", count: IdleAnimation.tilt.frameCount)
    static let sway = animationFrames(named: "idle-sway", count: IdleAnimation.sway.frameCount)

    static func frames(for animation: IdleAnimation) -> [NSImage] {
        switch animation {
        case .nod: return nod
        case .apron: return apron
        case .tilt: return tilt
        case .sway: return sway
        }
    }
}

private final class ScreenshotPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class EdgeHandleButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class FeedingView: NSView, NSMenuDelegate {
    override var isFlipped: Bool { true }
    private let mouth = NSPoint(x: 118, y: 118)
    private let center = NSPoint(x: 120, y: 132)
    private let radius: CGFloat = 94
    private var openness: CGFloat = 0
    private var target: CGFloat = 0
    private var hoverPoint: NSPoint?
    private var pendingDrop = false
    private var previewGeneration: UInt64 = 0
    private var previewTask: Task<Void, Never>?
    private let screenshotImport: ScreenshotImport
    private var screenshotCollection: ScreenshotCollection
    private var failedDrop = false
    private var flight: (image: NSImage, from: NSPoint, start: TimeInterval)?
    private var feedingSettleStart: TimeInterval?
    private var demoStart: TimeInterval?
    private var idlePlayback = IdlePlayback()
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    private var retrievalStart: TimeInterval?
    private var retrievalReturn: (fromFrame: Int, started: TimeInterval, useSequence: Bool)?
    private var inspectAfter: TimeInterval?
    private var closeAfter: TimeInterval?
    private var stackAnchor: NSPoint?
    private var openedFromMenu = false
    private var menuOpen = false
    private var isTuckedAtEdge = false
    private var tuckedOnRight = true
    private var edgeHoverStarted: TimeInterval?
    private var edgeHoverArmed = false
    private var selectionClickMonitors: [Any] = []
    private var outsideClickFallbackWasDown: Bool?
    private lazy var edgeHandleButton: NSButton = {
        let handle = EdgeHandleButton(frame: NSRect(x: 0, y: 0, width: 18, height: 50))
        handle.isBordered = false
        handle.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        handle.imagePosition = .imageOnly
        handle.setAccessibilityLabel("恢复桌宠")
        handle.toolTip = "悬停或点击以恢复桌宠"
        handle.target = self
        handle.action = #selector(restoreFromEdge)
        handle.wantsLayer = true
        return handle
    }()
    private lazy var edgePanel: NSPanel = {
        let frame = NSRect(x: 0, y: 0, width: 18, height: 50)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = "恢复桌宠"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = makeEdgeHandleContent(theme: settings.surfaceTheme)
        return panel
    }()
    private let updater = AppUpdater()
    private var updatePanel: NSPanel?
    private lazy var settings = PetSettings(
        updater: updater,
        onPaste: { [weak self] in self?.paste(nil) },
        onOpenFolder: { [weak self] in self?.openScreenshotFolder() },
        onStackStyleChange: { [weak self] style in self?.stack.stackStyle = style },
        onIdlePreview: { [weak self] in self?.previewIdle() },
        onThemeChange: { [weak self] theme in self?.applySurfaceTheme(theme) },
        screenshotCountProvider: { [weak self] in
            self?.screenshotCollection.counts.values.reduce(0, +) ?? 0
        }
    )
    private lazy var stack: ScreenshotStackView = {
        let view = ScreenshotStackView(frame: NSRect(origin: .zero, size: ScreenshotStackView.size))
        view.stackStyle = settings.stackStyle
        view.surfaceTheme = settings.surfaceTheme
        view.onTrash = { [weak self] url in self?.moveToTrash(url) }
        view.onUndoTrash = { [weak self] in self?.undoScreenshotTrash() }
        view.onViewAll = { [weak self] bucket in self?.openBucketFolder(bucket) }
        view.onSelectionModeChanged = { [weak self] in self?.screenshotSelectionChanged() }
        view.onLayoutSizeChanged = { [weak self] in self?.updateStackPanelSize() }
        view.onBatchDropCompleted = { [weak self] in self?.closeScreenshots() }
        return view
    }()
    private lazy var stackPanel: NSPanel = {
        let panel = ScreenshotPanel(contentRect: stack.frame, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
        panel.title = "暂存的截图"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = stack
        return panel
    }()

    override init(frame frameRect: NSRect) {
        let library = ScreenshotLibrary()
        screenshotImport = ScreenshotImport(library: library)
        screenshotCollection = ScreenshotCollection(library: library)
        super.init(frame: frameRect)
        screenshotCollection.prepare()
        _ = settings
        NotificationCenter.default.addObserver(self, selector: #selector(screenLayoutChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopEventHandling),
                                               name: NSApplication.willTerminateNotification, object: nil)
        registerForDraggedTypes(ScreenshotImport.draggedTypes)

        let ticker = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(ticker, forMode: .common)
        timer = ticker

        updater.onUpdateDiscovered = { [weak self] _ in
            self?.showUpdateBubble()
        }
        updater.onUpdateReadyToRestart = { [weak self] _ in
            self?.showUpdateBubble()
        }
        updater.startAutomaticChecks()
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        timer?.invalidate()
        previewTask?.cancel()
        selectionClickMonitors.forEach { NSEvent.removeMonitor($0) }
    }

    @objc private func stopEventHandling() {
        timer?.invalidate()
        timer = nil
        updater.stop()
        hideUpdateBubble()
        invalidateFeedingPreview()
        stopWatchingClicksOutsideSelection()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { invalidateFeedingPreview() }
        super.viewWillMove(toWindow: newWindow)
    }

    private func invalidateFeedingPreview() {
        previewGeneration &+= 1
        previewTask?.cancel()
        previewTask = nil
    }

    private func makeEdgeHandleContent(theme: PetSurfaceTheme) -> NSView {
        let frame = NSRect(x: 0, y: 0, width: 18, height: 50)
        edgeHandleButton.removeFromSuperview()
        edgeHandleButton.frame = frame
        edgeHandleButton.image = NSImage(
            systemSymbolName: tuckedOnRight ? "chevron.left" : "chevron.right",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        edgeHandleButton.layer?.backgroundColor = nil
        edgeHandleButton.layer?.borderWidth = 0

        if theme == .liquidGlass, #available(macOS 26.0, *) {
            edgeHandleButton.contentTintColor = .labelColor
            let glass = NSGlassEffectView(frame: frame)
            glass.cornerRadius = 9
            glass.contentView = edgeHandleButton
            return glass
        }

        let container = NSView(frame: frame)
        container.wantsLayer = true
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        container.layer?.cornerRadius = 9
        container.layer?.maskedCorners = tuckedOnRight
            ? [.layerMinXMinYCorner, .layerMinXMaxYCorner]
            : [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        container.layer?.masksToBounds = true
        container.layer?.backgroundColor = (isDark ? NSColor(white: 0.92, alpha: 0.94) : NSColor(white: 0.12, alpha: 0.92)).cgColor
        container.layer?.borderWidth = 0.75
        container.layer?.borderColor = (isDark ? NSColor.white.withAlphaComponent(0.28) : NSColor.white.withAlphaComponent(0.16)).cgColor
        edgeHandleButton.contentTintColor = isDark ? NSColor(white: 0.10, alpha: 1) : .white
        container.addSubview(edgeHandleButton)
        return container
    }

    private func applySurfaceTheme(_ theme: PetSurfaceTheme) {
        stack.surfaceTheme = theme
        edgePanel.contentView = makeEdgeHandleContent(theme: theme)
        if updatePanel?.isVisible == true {
            showUpdateBubble()
        }
    }

    private func showUpdateBubble() {
        guard !isTuckedAtEdge, let window else { return }
        let view = PetUpdateBubbleView(
            updater: updater,
            surfaceTheme: settings.surfaceTheme,
            onDismiss: { [weak self] in self?.hideUpdateBubble() }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: hosting.fittingSize)

        let panel = updatePanel ?? {
            let p = NSPanel(
                contentRect: hosting.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.title = "软件更新"
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.hidesOnDeactivate = false
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            return p
        }()
        updatePanel = panel
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)

        let workArea = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        let size = panel.frame.size
        let onRightHalf = window.frame.midX >= workArea.midX
        let leftX = window.frame.minX - size.width + 10
        let rightX = window.frame.maxX - 10
        let preferredX = onRightHalf
            ? (leftX >= workArea.minX ? leftX : rightX)
            : (rightX + size.width <= workArea.maxX ? rightX : leftX)
        let origin = NSPoint(
            x: max(workArea.minX + 8, min(preferredX, workArea.maxX - size.width - 8)),
            y: max(workArea.minY + 8, min(window.frame.maxY - size.height - 8, workArea.maxY - size.height - 8))
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    private func hideUpdateBubble() {
        updatePanel?.orderOut(nil)
    }

    @objc private func handleUpdateMenuAction() {
        switch updater.state {
        case .readyToRestart:
            updater.restartToUpdate()
        case .available(let release):
            if updater.canInstallInPlace && release.zipAssetURL != nil {
                showUpdateBubble()
                updater.downloadUpdate()
            } else {
                updater.openReleasePage()
            }
        case .downloading:
            showUpdateBubble()
        default:
            settings.show()
            updater.checkForUpdates(userInitiated: true)
        }
    }

    private func menuIcon(_ symbolName: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        let paste = menu.addItem(withTitle: "收下剪贴板图片", action: #selector(paste(_:)), keyEquivalent: "")
        paste.target = self
        paste.image = menuIcon("doc.on.clipboard")
        paste.isEnabled = flight == nil && !pendingDrop && demoStart == nil

        let reveal = menu.addItem(withTitle: "在访达查看截图", action: #selector(openScreenshotFolder), keyEquivalent: "")
        reveal.target = self
        reveal.image = menuIcon("folder")

        let demo = menu.addItem(withTitle: "演示投喂", action: #selector(runDemo), keyEquivalent: "")
        demo.target = self
        demo.image = menuIcon("sparkles")
        demo.isEnabled = flight == nil && !pendingDrop && demoStart == nil
        if screenshotCollection.canRestoreTrash() {
            let undo = menu.addItem(withTitle: "撤销移到废纸篓", action: #selector(undoScreenshotTrash), keyEquivalent: "")
            undo.target = self
            undo.image = menuIcon("arrow.uturn.backward")
            undo.isEnabled = !pendingDrop
        }
        if failedDrop {
            let notice = menu.addItem(withTitle: "上一次未能接收图片", action: nil, keyEquivalent: "")
            notice.image = menuIcon("exclamationmark.triangle")
            notice.isEnabled = false
        }

        menu.addItem(.separator())

        let onRightHalf = window.map { isOnRightHalf($0) } ?? true
        let tuck = menu.addItem(withTitle: "收起到屏幕边缘", action: #selector(tuckAtEdge), keyEquivalent: "")
        tuck.target = self
        tuck.image = menuIcon(onRightHalf ? "sidebar.right" : "sidebar.left")

        let openSettings = menu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: "")
        openSettings.target = self
        openSettings.image = menuIcon("gearshape")

        let updateTitle: String
        let updateIcon: String
        var updateEnabled = true
        switch updater.state {
        case .available(let release):
            updateTitle = "发现新版本 \(release.version.displayString)…"
            updateIcon = "arrow.down.circle"
        case .downloading(_, let progress):
            updateTitle = "下载更新中 \(Int((progress * 100).rounded()))%"
            updateIcon = "arrow.down.circle"
        case .readyToRestart(let release, _):
            updateTitle = "重启以更新 (\(release.version.displayString))"
            updateIcon = "arrow.clockwise.circle"
        case .checking:
            updateTitle = "正在检查更新…"
            updateIcon = "arrow.triangle.2.circlepath"
            updateEnabled = false
        default:
            updateTitle = "检查更新…"
            updateIcon = "arrow.triangle.2.circlepath"
        }
        let updateItem = menu.addItem(withTitle: updateTitle, action: #selector(handleUpdateMenuAction), keyEquivalent: "")
        updateItem.target = self
        updateItem.image = menuIcon(updateIcon)
        updateItem.isEnabled = updateEnabled

        menu.addItem(.separator())

        let quit = menu.addItem(withTitle: "退出桌宠", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        quit.image = menuIcon("power")

        return menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuOpen = true
        inspectAfter = nil
    }

    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    @objc private func tuckAtEdge() {
        guard !isTuckedAtEdge, let window, positionEdgeHandle(for: window) else { return }
        invalidateFeedingPreview()
        closeScreenshots()
        hideUpdateBubble()
        isTuckedAtEdge = true
        edgeHoverStarted = nil
        edgeHoverArmed = !edgePanel.frame.contains(NSEvent.mouseLocation)
        flight = nil
        demoStart = nil
        hoverPoint = nil
        openness = 0
        target = pendingDrop ? 1 : 0
        _ = idlePlayback.update(at: ProcessInfo.processInfo.systemUptime, canPlay: false)
        window.orderOut(nil)
        edgePanel.orderFrontRegardless()
    }

    @objc private func restoreFromEdge() {
        guard isTuckedAtEdge, let window else { return }
        isTuckedAtEdge = false
        edgePanel.orderOut(nil)
        let origin = PetWindowPlacement.visibleOrigin(for: window.frame.origin, windowSize: window.frame.size,
                                                      in: NSScreen.screens.map(\.visibleFrame))
        if origin != window.frame.origin { window.setFrameOrigin(origin) }
        inspectAfter = .infinity
        window.orderFrontRegardless()
        needsDisplay = true
    }

    private func isOnRightHalf(_ window: NSWindow) -> Bool {
        let area = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        return window.frame.midX >= area.midX
    }

    @discardableResult
    private func positionEdgeHandle(for window: NSWindow) -> Bool {
        guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return false }
        let onRight = window.frame.midX >= area.midX
        tuckedOnRight = onRight
        edgePanel.contentView = makeEdgeHandleContent(theme: settings.surfaceTheme)
        let size = edgePanel.frame.size
        let x = onRight ? (area.maxX - size.width) : area.minX
        let y = max(area.minY, min(window.frame.midY - size.height / 2, area.maxY - size.height))
        edgePanel.setFrameOrigin(NSPoint(x: x, y: y))
        return true
    }

    @objc private func screenLayoutChanged() {
        guard isTuckedAtEdge, let window else { return }
        positionEdgeHandle(for: window)
    }

    private func updateEdgeHover(at now: TimeInterval, cursor: NSPoint) {
        guard edgePanel.frame.contains(cursor) else {
            edgeHoverStarted = nil
            edgeHoverArmed = true
            return
        }
        guard edgeHoverArmed, NSEvent.pressedMouseButtons == 0 else {
            edgeHoverStarted = nil
            return
        }
        if let started = edgeHoverStarted {
            if now - started >= 0.30 { restoreFromEdge() }
        } else {
            edgeHoverStarted = now
        }
    }

    @objc private func showSettings() {
        closeScreenshots()
        settings.show()
    }

    private func distance(_ point: NSPoint, from origin: NSPoint) -> CGFloat {
        hypot(point.x - origin.x, point.y - origin.y)
    }

    private func smooth(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    private func aim(at point: NSPoint) {
        hoverPoint = point
        let inside = distance(point, from: center) < radius
        let proximity = 1 - (distance(point, from: mouth) - 17) / 87
        target = inside ? 0.42 + 0.58 * smooth(proximity) : 0
    }

    private func updateDrag(_ sender: NSDraggingInfo, entering: Bool = false) -> NSDragOperation {
        guard !(sender.draggingSource is ScreenshotStackView), flight == nil, !pendingDrop,
              sender.draggingSourceOperationMask.contains(.copy) else { return [] }
        if entering { invalidateFeedingPreview() }
        closeScreenshots()
        demoStart = nil
        let point = convert(sender.draggingLocation, from: nil)
        aim(at: point)
        return distance(point, from: center) < radius ? .copy : []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { updateDrag(sender, entering: true) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        hoverPoint = nil
        if !pendingDrop && flight == nil { target = 0 }
        needsDisplay = true
    }

    private func dropFailed() {
        pendingDrop = false
        hoverPoint = nil
        target = 0
        failedDrop = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !(sender.draggingSource is ScreenshotStackView), flight == nil, !pendingDrop,
              let window, window.isVisible, !isTuckedAtEdge else { return false }
        let point = convert(sender.draggingLocation, from: nil)
        guard distance(point, from: center) < radius else { return false }
        let sources = screenshotImport.dropSources(from: sender.draggingPasteboard)
        guard !sources.isEmpty else {
            dropFailed()
            return false
        }
        invalidateFeedingPreview()
        let generation = previewGeneration
        pendingDrop = true
        target = 1
        screenshotImport.importSources(sources) { [weak self, weak window] results in
            guard let self, self.pendingDrop else { return }
            let imported = results.compactMap { try? $0.get() }
            guard let first = imported.first else {
                self.dropFailed()
                return
            }
            self.pendingDrop = false
            self.screenshotCollection.didImport(imported)
            self.failedDrop = false
            self.closeScreenshots()
            guard self.previewGeneration == generation, let window, self.window === window,
                  window.isVisible, !self.isTuckedAtEdge else {
                self.draggingExited(nil)
                return
            }
            self.previewTask = Task { @MainActor [weak self, weak window] in
                let preview = await ScreenshotThumbnail.preview(for: first, pixelLimit: 240)
                guard let self, self.previewGeneration == generation else { return }
                self.previewTask = nil
                guard !Task.isCancelled, let window, self.window === window, window.isVisible,
                      !self.isTuckedAtEdge, self.flight == nil, self.demoStart == nil, !self.pendingDrop else { return }
                if let preview {
                    self.closeScreenshots()
                    self.startFlight(preview, from: point)
                } else {
                    self.draggingExited(nil)
                }
            }
        }
        return true
    }

    private func receive(_ staged: ScreenshotImport.StagedFile, from point: NSPoint) -> Bool {
        let saved: URL
        do {
            saved = try screenshotImport.finish(staged)
        } catch {
            dropFailed()
            return false
        }
        pendingDrop = false
        screenshotCollection.didImport(saved)
        failedDrop = false
        closeScreenshots()
        if isTuckedAtEdge {
            target = 0
            return true
        }
        if let image = NSImage(contentsOf: saved) {
            startFlight(image, from: point)
        } else {
            draggingExited(nil)
        }
        return true
    }

    @objc private func paste(_ sender: Any?) {
        guard flight == nil, !pendingDrop, demoStart == nil else { return }
        guard let data = ScreenshotClipboard.imageData(from: .general) else {
            showScreenshotError("剪贴板里没有图片")
            return
        }
        invalidateFeedingPreview()
        do {
            let point = NSPoint(x: bounds.maxX - 43, y: mouth.y + 43)
            if !receive(try screenshotImport.stage(data), from: point) {
                showScreenshotError("无法保存剪贴板图片")
            }
        } catch {
            showScreenshotError("无法保存剪贴板图片", error: error)
        }
    }

    @objc private func openScreenshotFolder() {
        openBucketFolder(.screenshots)
    }

    private func openBucketFolder(_ bucket: StorageBucket) {
        do {
            let directory = try screenshotCollection.directoryForReveal(in: bucket)
            guard NSWorkspace.shared.open(directory) else { throw CocoaError(.fileReadUnknown) }
            closeScreenshots()
        } catch {
            showScreenshotError("无法打开\(bucket.folderTitle)", error: error)
        }
    }

    private func moveToTrash(_ url: URL) {
        do {
            let results = screenshotCollection.trashItems(at: [url])
            guard let first = results.first else { return }
            _ = try first.get()
            stack.didTrash(url, collection: screenshotCollection,
                           canUndo: screenshotCollection.canRestoreTrash())
        } catch {
            showScreenshotError("无法移到废纸篓", error: error)
        }
    }

    @objc private func undoScreenshotTrash() {
        guard !pendingDrop else { return }
        do {
            let results = screenshotCollection.restoreTrash()
            guard let first = results.first else { return }
            let restored = try first.get()
            let bucket = StorageBucket.allCases.first { bucket in
                screenshotCollection.items(in: bucket).contains { $0.url == restored }
            } ?? .screenshots
            if stackPanel.isVisible {
                stack.didRestore(restored, bucket: bucket, collection: screenshotCollection)
            } else {
                startRetrieval(fromMenu: true)
            }
        } catch {
            showScreenshotError("无法恢复文件", error: error)
        }
    }

    private func showScreenshotError(_ message: String, error: Error? = nil) {
        let alert = NSAlert()
        alert.messageText = message
        if let error { alert.informativeText = error.localizedDescription }
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    private func startRetrieval(fromMenu: Bool) {
        guard !pendingDrop, flight == nil, demoStart == nil,
              retrievalStart == nil else { return }
        screenshotCollection.reload()
        guard !screenshotCollection.nonemptyBuckets.isEmpty else {
            inspectAfter = .infinity
            return
        }
        openedFromMenu = fromMenu
        feedingSettleStart = nil
        retrievalReturn = nil
        retrievalStart = ProcessInfo.processInfo.systemUptime
        inspectAfter = nil
        closeAfter = nil
        needsDisplay = true
    }

    private func closeScreenshots() {
        inspectAfter = nil
        closeAfter = nil
        guard let start = retrievalStart else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let currentFrame = min(RetrievalAnimation.frames.count - 1, max(0, Int((now - start) * RetrievalAnimation.frameRate)))
        retrievalStart = nil
        if currentFrame > 0 {
            let useSequence = currentFrame >= RetrievalAnimation.frames.count - 3
            retrievalReturn = (currentFrame, now, useSequence)
        } else {
            retrievalReturn = nil
        }
        stackAnchor = nil
        stack.endSelection()
        stackPanel.parent?.removeChildWindow(stackPanel)
        stackPanel.orderOut(nil)
        stackPanel.setContentSize(stack.preferredSize)
        needsDisplay = true
    }

    private func updateStackPanelSize() {
        guard retrievalStart != nil, let window, stackPanel.isVisible else { return }
        stackPanel.setContentSize(stack.preferredSize)
        positionStack(beside: window)
    }

    private func screenshotSelectionChanged() {
        if stack.isSelecting {
            watchForClicksOutsideSelection()
        } else {
            stopWatchingClicksOutsideSelection()
        }
        guard retrievalStart != nil, let window, stackPanel.isVisible else { return }
        stackPanel.setContentSize(stack.preferredSize)
        positionStack(beside: window)
        if stack.isSelecting {
            stackPanel.makeKey()
            stackPanel.makeFirstResponder(stack)
        }
    }

    private func watchForClicksOutsideSelection() {
        stopWatchingClicksOutsideSelection()
        let local = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
            self?.dismissSelection(afterClickAt: point)
            return event
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            let point = event.cgEvent?.unflippedLocation ?? NSEvent.mouseLocation
            self?.dismissSelection(afterClickAt: point)
        }
        selectionClickMonitors = [local, global].compactMap { $0 }
        if global == nil || local == nil {
            NSLog("EatYourFile: mouse monitor unavailable; polling for clicks outside the selection.")
            outsideClickFallbackWasDown = NSEvent.pressedMouseButtons & 1 != 0
        }
    }

    private func stopWatchingClicksOutsideSelection() {
        let monitors = selectionClickMonitors
        selectionClickMonitors.removeAll()
        outsideClickFallbackWasDown = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
    }

    private func dismissSelection(afterClickAt point: NSPoint) {
        guard stack.isSelecting, stackPanel.isVisible, let window,
              !stack.isDraggingImage, !stack.isMenuOpen, !menuOpen,
              !window.frame.contains(point), !stackPanel.frame.contains(point) else { return }
        closeScreenshots()
    }

    private func positionStack(beside petWindow: NSWindow) {
        let frame = petWindow.frame
        let workArea = (petWindow.screen ?? NSScreen.main)?.visibleFrame ?? frame
        let size = stackPanel.frame.size
        let onRightHalf = frame.midX >= workArea.midX
        let leftX = frame.minX - size.width + 24
        let rightX = frame.maxX - 24
        let preferredX: CGFloat
        if onRightHalf {
            preferredX = leftX >= workArea.minX ? leftX : rightX
        } else {
            preferredX = rightX + size.width <= workArea.maxX ? rightX : leftX
        }
        stack.opensToLeft = preferredX < frame.midX
        stackPanel.setFrameOrigin(NSPoint(
            x: max(workArea.minX, min(preferredX, workArea.maxX - size.width)),
            y: max(workArea.minY, min(frame.midY + ScreenshotStackView.size.height / 2 - size.height,
                                      workArea.maxY - size.height))
        ))
        stackAnchor = frame.origin
    }

    private func updateRetrieval(at now: TimeInterval, cursor: NSPoint, overPet: Bool) {
        guard let window, !pendingDrop, flight == nil,
              demoStart == nil, hoverPoint == nil else {
            retrievalReturn = nil
            return
        }
        if let returning = retrievalReturn {
            let duration = returning.useSequence
                ? Double(RetrievalAnimation.returnFrames.count - 1) / RetrievalAnimation.returnFrameRate
                : RetrievalAnimation.returnDuration
            if now - returning.started >= duration {
                retrievalReturn = nil
            }
            needsDisplay = true
        }
        if let retrievalStart {
            let sequenceDuration = Double(RetrievalAnimation.frames.count - 1) / RetrievalAnimation.frameRate
            if now - retrievalStart < sequenceDuration {
                needsDisplay = true
            } else if !stackPanel.isVisible {
                needsDisplay = true
                stack.present(screenshotCollection, at: now)
                stackPanel.setContentSize(stack.preferredSize)
                positionStack(beside: window)
                window.addChildWindow(stackPanel, ordered: .above)
                if openedFromMenu {
                    stackPanel.makeKeyAndOrderFront(nil)
                } else {
                    stackPanel.orderFrontRegardless()
                }
                closeAfter = now + (openedFromMenu ? 5 : 0.75)
            } else {
                stack.animate(at: now)
                let moved = stackAnchor != window.frame.origin
                let movingPet = moved && NSEvent.pressedMouseButtons & 1 != 0
                if moved && !movingPet { positionStack(beside: window) }
                if movingPet || overPet || stackPanel.frame.contains(cursor) || stack.isDraggingImage ||
                    stack.isMenuOpen || stack.isSelecting {
                    closeAfter = nil
                } else if let closeAfter {
                    if now >= closeAfter { closeScreenshots() }
                } else {
                    closeAfter = now + 0.35
                }
            }
        } else if !menuOpen && overPet && NSEvent.pressedMouseButtons == 0 {
            if let inspectAfter {
                if now >= inspectAfter { startRetrieval(fromMenu: false) }
            } else {
                inspectAfter = now + settings.hoverDelay
            }
        } else {
            inspectAfter = nil
        }
    }

    @objc private func runDemo() {
        guard flight == nil, !pendingDrop, demoStart == nil else { return }
        invalidateFeedingPreview()
        closeScreenshots()
        demoStart = ProcessInfo.processInfo.systemUptime
    }

    private lazy var demoImage = NSImage(size: NSSize(width: 160, height: 105), flipped: true) { rect in
        NSColor(calibratedRed: 0.91, green: 0.93, blue: 0.98, alpha: 1).setFill()
        rect.fill()
        NSColor(calibratedRed: 0.35, green: 0.43, blue: 0.73, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 160, height: 17).fill()
        let ink = NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.36, alpha: 1)
        ("示例截图" as NSString).draw(at: NSPoint(x: 12, y: 30),
            withAttributes: [.font: NSFont.systemFont(ofSize: 18, weight: .semibold), .foregroundColor: ink])
        ink.withAlphaComponent(0.23).setFill()
        NSRect(x: 13, y: 61, width: 124, height: 4).fill()
        NSRect(x: 13, y: 73, width: 84, height: 4).fill()
        return true
    }

    private func demoPoint(at time: TimeInterval) -> NSPoint {
        let t = smooth(CGFloat(time / 1.6))
        return NSPoint(x: 214 - 82 * t, y: 219 - 83 * t)
    }

    private func startFlight(_ image: NSImage, from point: NSPoint) {
        flight = (image, point, ProcessInfo.processInfo.systemUptime)
        feedingSettleStart = nil
        hoverPoint = nil
        target = 1
    }

    private func previewIdle() {
        guard settings.idleAnimationsEnabled, flight == nil, !pendingDrop,
              demoStart == nil, hoverPoint == nil else { return }
        closeScreenshots()
        idlePlayback.playNow(at: ProcessInfo.processInfo.systemUptime)
        needsDisplay = true
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, now - lastTick)
        lastTick = now
        let cursor = NSEvent.mouseLocation
        if isTuckedAtEdge {
            updateEdgeHover(at: now, cursor: cursor)
            return
        }
        if let wasDown = outsideClickFallbackWasDown {
            let isDown = NSEvent.pressedMouseButtons & 1 != 0
            outsideClickFallbackWasDown = isDown
            if isDown && !wasDown { dismissSelection(afterClickAt: cursor) }
        }
        let mouseDown = NSEvent.pressedMouseButtons != 0
        if hoverPoint != nil, demoStart == nil, !pendingDrop, flight == nil,
           !mouseDown || window?.frame.contains(cursor) == false {
            draggingExited(nil)
        }
        let wasAnimating = demoStart != nil || flight != nil || feedingSettleStart != nil || abs(target - openness) > 0.002
        if let demoStart {
            let time = now - demoStart
            let point = demoPoint(at: time)
            aim(at: point)
            if time >= 1.6 {
                self.demoStart = nil
                startFlight(demoImage, from: point)
            }
        }
        if let flight {
            let elapsed = now - flight.start
            let biteDuration = Double(FeedingAnimation.frames.count - FeedingAnimation.firstBiteFrame)
                / FeedingAnimation.frameRate
            if elapsed >= FeedingAnimation.biteDelay + biteDuration {
                self.flight = nil
                feedingSettleStart = now
                openness = 0
                target = 0
            }
        }
        if let settleStart = feedingSettleStart {
            if pendingDrop || hoverPoint != nil || flight != nil || demoStart != nil ||
                now - settleStart >= FeedingAnimation.settleHold + FeedingAnimation.settleFade {
                feedingSettleStart = nil
            }
        }
        openness += (target - openness) * CGFloat(1 - exp(-dt * 25))
        let overPet = window.map { window in
            distance(convert(window.convertPoint(fromScreen: cursor), from: nil), from: center) < radius
        } ?? false
        updateRetrieval(at: now, cursor: cursor, overPet: overPet)
        let canIdle = settings.idleAnimationsEnabled && window?.isVisible == true && !overPet &&
            !menuOpen && !pendingDrop && hoverPoint == nil && retrievalStart == nil &&
            retrievalReturn == nil && flight == nil && feedingSettleStart == nil &&
            demoStart == nil && abs(target - openness) < 0.002 &&
            !(mouseDown && window?.frame.contains(cursor) == true)
        let idleChanged = idlePlayback.update(at: now, canPlay: canIdle)
        if wasAnimating || hoverPoint != nil || idleChanged { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        // A minimal alpha fill leaves the transparent margins available for drag events.
        NSColor(white: 0.5, alpha: 1.0 / 255).setFill()
        bounds.fill(using: .copy)

        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = flight.map { now - $0.start } ?? 0
        var frame = Int((openness * CGFloat(FeedingAnimation.lastOpeningFrame)).rounded())
        if flight != nil, elapsed >= FeedingAnimation.biteDelay {
            let biteFrame = Int((elapsed - FeedingAnimation.biteDelay) * FeedingAnimation.frameRate)
            frame = min(FeedingAnimation.frames.count - 1, FeedingAnimation.firstBiteFrame + biteFrame)
        }
        let character: NSImage
        var standbyFraction = 0.0
        if let retrievalStart {
            let elapsed = now - retrievalStart
            let frames = RetrievalAnimation.frames
            character = frames[min(frames.count - 1, max(0, Int(elapsed * RetrievalAnimation.frameRate)))]
        } else if let returning = retrievalReturn, flight == nil, demoStart == nil, hoverPoint == nil, !pendingDrop {
            if returning.useSequence {
                let frames = RetrievalAnimation.returnFrames
                let index = min(frames.count - 1, max(0, Int((now - returning.started) * RetrievalAnimation.returnFrameRate)))
                character = frames[index]
            } else {
                let frames = RetrievalAnimation.frames
                let t = min(1, max(0, (now - returning.started) / RetrievalAnimation.returnDuration))
                character = frames[min(frames.count - 1, returning.fromFrame)]
                standbyFraction = t * t * (3 - 2 * t)
            }
        } else if let settleStart = feedingSettleStart, flight == nil, demoStart == nil, hoverPoint == nil, !pendingDrop {
            let elapsed = now - settleStart
            let t = min(1, max(0, (elapsed - FeedingAnimation.settleHold) / FeedingAnimation.settleFade))
            character = FeedingAnimation.frames.last!
            standbyFraction = t * t * (3 - 2 * t)
        } else if let idle = idlePlayback.current, flight == nil, demoStart == nil, hoverPoint == nil, !pendingDrop {
            let frames = IdleFrames.frames(for: idle.animation)
            let elapsed = now - idle.started
            character = frames[min(frames.count - 1, max(0, Int(elapsed * IdleAnimation.frameRate)))]
            standbyFraction = idle.animation.standbyFraction(at: elapsed)
        } else {
            character = FeedingAnimation.frames[frame]
        }
        drawCharacter(character, standbyFraction: standbyFraction)

        if let demoStart {
            drawCard(demoImage, at: demoPoint(at: now - demoStart), width: 64, angle: 0)
        }
        if let flight, elapsed < 0.28 {
            let t = smooth(CGFloat((elapsed - 0.07) / 0.21))
            let point = NSPoint(x: flight.from.x + (mouth.x - flight.from.x) * t,
                                y: flight.from.y + (mouth.y - flight.from.y) * t)
            drawCard(flight.image, at: point, width: 64 * (1 - t), angle: -0.25 * t)
        }
    }

    private func drawCharacter(_ image: NSImage, standbyFraction: CGFloat) {
        guard standbyFraction > 0, let context = NSGraphicsContext.current?.cgContext else {
            image.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return
        }
        // Blend premultiplied frames in an isolated layer so overlapping pixels stay opaque.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        image.draw(in: bounds, from: .zero, operation: .sourceOver,
                   fraction: 1 - standbyFraction, respectFlipped: true, hints: nil)
        FeedingAnimation.frames[0].draw(in: bounds, from: .zero, operation: .plusLighter,
                                        fraction: standbyFraction, respectFlipped: true, hints: nil)
        context.endTransparencyLayer()
    }

    private func drawCard(_ image: NSImage, at point: NSPoint, width: CGFloat, angle: CGFloat) {
        guard width > 1, image.size.width > 0, image.size.height > 0 else { return }
        let scale = min(width / image.size.width, width * 0.8 / image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let rect = NSRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        NSGraphicsContext.saveGraphicsState()
        let transform = AffineTransform(translationByX: point.x, byY: point.y)
        (transform as NSAffineTransform).concat()
        (AffineTransform(rotationByRadians: angle) as NSAffineTransform).concat()
        NSColor.white.setFill()
        rect.insetBy(dx: -1, dy: -1).fill()
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = NSPanel(contentRect: canvas, styleMask: [.borderless, .nonactivatingPanel],
                     backing: .buffered, defer: false)
window.title = "DS 娘 · 截图桌宠"
window.isOpaque = false
window.backgroundColor = .clear
window.hasShadow = false
window.hidesOnDeactivate = false
window.level = .floating
window.isMovableByWindowBackground = true
window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
window.contentView = FeedingView(frame: canvas)
let placement = PetWindowPlacement()
placement.restore(window)
window.delegate = placement
window.orderFrontRegardless()
app.run()

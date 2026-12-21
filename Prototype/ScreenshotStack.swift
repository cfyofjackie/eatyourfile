import AppKit

enum ScreenshotStackStyle: Int, CaseIterable {
    case staggered
    case fan

    var title: String {
        switch self {
        case .staggered: return "交错堆叠"
        case .fan: return "扑克牌展开"
        }
    }

    func placement(depth: Int, visible: Int) -> (x: CGFloat, y: CGFloat, angle: CGFloat) {
        switch self {
        case .staggered:
            return ([0, -11, 13][depth], -CGFloat(depth) * 5, [0, -0.065, 0.08][depth])
        case .fan:
            guard visible > 1 else { return (0, 0, 0) }
            return ([13, -5, -19][depth], [0, 1, 5][depth], [0.052, -0.035, -0.13][depth])
        }
    }
}

extension StorageBucket {
    var displayTitle: String {
        switch self {
        case .screenshots: return "图片"
        case .videos: return "视频"
        case .files: return "文件"
        }
    }

    var unit: String {
        switch self {
        case .screenshots: return "张"
        case .videos, .files: return "个"
        }
    }

    var emptyTitle: String {
        switch self {
        case .screenshots: return "暂无图片"
        case .videos: return "暂无视频"
        case .files: return "暂无文件"
        }
    }

    var copyTitle: String {
        switch self {
        case .screenshots: return "复制图片"
        case .videos: return "复制视频"
        case .files: return "复制文件"
        }
    }

    var folderTitle: String {
        switch self {
        case .screenshots: return "图片文件夹"
        case .videos: return "视频文件夹"
        case .files: return "文件夹"
        }
    }
}

private final class MonochromeSurfaceView: NSView {
    private let cornerRadius: CGFloat

    init(frame: NSRect, cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
        let fill = isDark ? NSColor(white: 0.11, alpha: 0.96) : NSColor(white: 0.99, alpha: 0.97)
        let stroke = isDark ? NSColor.white.withAlphaComponent(0.15) : NSColor.black.withAlphaComponent(0.11)
        fill.setFill()
        path.fill()
        stroke.setStroke()
        path.lineWidth = 0.75
        path.stroke()
    }
}

private final class CategorySelectionIndicator: NSView {
    var surfaceTheme: PetSurfaceTheme = .monochrome { didSet { needsDisplay = true } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let pill = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
        if surfaceTheme == .monochrome {
            let fill = isDark ? NSColor(white: 0.92, alpha: 1) : NSColor(white: 0.12, alpha: 1)
            fill.setFill()
        } else {
            NSColor.labelColor.withAlphaComponent(0.13).setFill()
        }
        path.fill()
    }
}

private final class CapsulePillButton: NSButton {
    var surfaceTheme: PetSurfaceTheme = .monochrome { didSet { needsDisplay = true } }
    var isSelectedPill = false { didSet { needsDisplay = true } }
    var drawsSelectionFill = true { didSet { needsDisplay = true } }
    var filledWhenEnabled = false { didSet { needsDisplay = true } }
    var triggersOnMouseDown = false
    var symbolName: String? { didSet { needsDisplay = true } }
    var fontSize: CGFloat = 12 { didSet { needsDisplay = true } }
    private var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if triggersOnMouseDown {
            if let action {
                sendAction(action, to: target)
            }
            return
        }
        super.mouseDown(with: event)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let pressed = cell?.isHighlighted == true
        let pill = bounds.insetBy(dx: 1, dy: 1)
        let radius = pill.height / 2
        let path = NSBezierPath(roundedRect: pill, xRadius: radius, yRadius: radius)

        if isSelectedPill {
            if drawsSelectionFill {
                if surfaceTheme == .monochrome {
                    let fill = isDark
                        ? NSColor(white: isHovered ? 0.98 : 0.92, alpha: 1)
                        : NSColor(white: isHovered ? 0.18 : 0.12, alpha: 1)
                    fill.setFill()
                } else {
                    NSColor.labelColor.withAlphaComponent(isHovered ? 0.16 : 0.12).setFill()
                }
                path.fill()
            }
        } else if filledWhenEnabled {
            let alpha: CGFloat = !isEnabled ? 0.04 : (pressed ? 0.20 : (isHovered ? 0.15 : 0.09))
            NSColor.labelColor.withAlphaComponent(alpha).setFill()
            path.fill()
        } else if isEnabled && (isHovered || pressed) {
            NSColor.labelColor.withAlphaComponent(pressed ? 0.14 : 0.08).setFill()
            path.fill()
        }

        if let symbolName,
           let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: fontSize, weight: .medium)
            let styled = symbol.withSymbolConfiguration(config) ?? symbol
            let tint: NSColor = isEnabled ? .labelColor : .tertiaryLabelColor
            let drawRect = NSRect(x: pill.midX - styled.size.width / 2,
                                  y: pill.midY - styled.size.height / 2,
                                  width: styled.size.width, height: styled.size.height)
            let tinted = NSImage(size: styled.size, flipped: false) { rect in
                styled.draw(in: rect)
                tint.set()
                rect.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1)
            return
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let textColor: NSColor
        if !isEnabled {
            textColor = .tertiaryLabelColor
        } else if isSelectedPill && surfaceTheme == .monochrome {
            textColor = isDark ? NSColor(white: 0.08, alpha: 1) : .white
        } else if isSelectedPill || filledWhenEnabled || isHovered {
            textColor = .labelColor
        } else {
            textColor = .secondaryLabelColor
        }
        let weight: NSFont.Weight = isSelectedPill ? .semibold : .medium
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: textColor,
            .paragraphStyle: paragraph
        ]
        let text = title as NSString
        let size = text.size(withAttributes: attributes)
        let textRect = NSRect(x: pill.minX + 4, y: pill.midY - size.height / 2,
                              width: max(0, pill.width - 8), height: size.height)
        text.draw(in: textRect, withAttributes: attributes)
    }
}

final class ScreenshotStackView: NSView, NSDraggingSource, NSMenuDelegate {
    static let size = NSSize(width: 314, height: 232)
    static let selectionSize = NSSize(width: 314, height: 334)
    static let categoryBarOffset: CGFloat = 40
    static let openingDuration: TimeInterval = 0.36
    override var isFlipped: Bool { true }
    var stackStyle: ScreenshotStackStyle = .staggered { didSet { needsDisplay = true } }
    var surfaceTheme: PetSurfaceTheme = .monochrome { didSet { applySurfaceTheme() } }
    var opensToLeft: Bool = true

    var showsCategoryBar: Bool { visibleBuckets.count > 1 }
    var preferredSize: NSSize {
        let base = isSelecting ? Self.selectionSize : Self.size
        let extra = showsCategoryBar ? Self.categoryBarOffset : 0
        return NSSize(width: base.width, height: base.height + extra)
    }

    private var topOffset: CGFloat { showsCategoryBar ? Self.categoryBarOffset : 0 }
    private var card: NSRect { NSRect(x: 27, y: 24 + topOffset, width: 260, height: 158) }
    private var cardFace: NSRect {
        NSRect(x: -card.width / 2, y: -card.height / 2, width: card.width, height: card.height)
    }

    private let thumbnailCache = NSCache<NSURL, NSImage>()
    private var pendingThumbnails: Set<URL> = []
    private var itemsByBucket: [StorageBucket: [StoredItem]] = [:]
    private var visibleBuckets: [StorageBucket] = []
    private(set) var activeBucket: StorageBucket = .screenshots
    private var currentItems: [StoredItem] { itemsByBucket[activeBucket] ?? [] }
    private var images: [URL] { currentItems.map(\.url) }
    private var index = 0
    private var beganOpening: TimeInterval = 0
    private var beganFlip: TimeInterval = 0
    private var flipDirection = 0
    private var didFinishScroll = false
    private var lastScroll: TimeInterval = 0
    private var scrollDistance: CGFloat = 0
    private var pressed: (point: NSPoint, image: URL, downEvent: NSEvent)?
    private var isHoveringFrontCard = false
    private(set) var isDraggingImage = false
    private(set) var isMenuOpen = false
    private(set) var isSelecting = false
    private var selected: Set<URL> = []
    private var isDraggingBatch = false
    private var copyFeedbackUntil: TimeInterval?
    private var batchCopyFeedbackUntil: TimeInterval?
    private var undoFeedbackUntil: TimeInterval?
    var onTrash: ((URL) -> Void)?
    var onUndoTrash: (() -> Void)?
    var onViewAll: ((StorageBucket) -> Void)?
    var onSelectionModeChanged: (() -> Void)?
    var onLayoutSizeChanged: (() -> Void)?
    var onBatchDropCompleted: (() -> Void)?

    private var bucketBarContainer: NSView!
    private let bucketBarContent = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 34))
    private let categoryIndicator = CategorySelectionIndicator(frame: .zero)
    private var bucketButtons: [CapsulePillButton] = []

    private var footerContainer: NSView!
    private let footerControls = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 34))
    private let previous = CapsulePillButton(frame: .zero)
    private let next = CapsulePillButton(frame: .zero)
    private let count = NSTextField(labelWithString: "")
    private let copy = CapsulePillButton(frame: .zero)
    private let all = CapsulePillButton(frame: .zero)
    private let multi = CapsulePillButton(frame: .zero)

    private var selectionContainer: NSView!
    private let selectionContent = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 96))
    private let selectionStrip = ScreenshotSelectionStrip(frame: NSRect(x: 6, y: 40, width: 248, height: 48))
    private let batchHandle = ScreenshotBatchHandle(title: "拖出")
    private let batchCopy = CapsulePillButton(frame: .zero)
    private let batchOpenFolder = CapsulePillButton(frame: .zero)

    private var undoContainer: NSView!
    private let undoContent = NSView(frame: NSRect(x: 0, y: 0, width: 172, height: 32))
    private let undo = CapsulePillButton(frame: NSRect(x: 4, y: 3, width: 164, height: 26))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        thumbnailCache.countLimit = 40

        // Top category capsule bar — exact same 34px themed capsule style as footer
        let barFrame = NSRect(x: 27, y: 8, width: 260, height: 34)
        bucketBarContainer = makeSurfaceContainer(frame: barFrame, cornerRadius: barFrame.height / 2, content: bucketBarContent)
        bucketBarContainer.isHidden = true
        addSubview(bucketBarContainer)

        // Bottom action capsule bar — 34px themed capsule with unified CapsulePillButtons
        let footerSize = NSSize(width: 260, height: 34)
        let controls = footerControls
        let pillHeight: CGFloat = 26
        let pillY = (footerSize.height - pillHeight) / 2

        previous.frame = NSRect(x: 4, y: pillY, width: 24, height: pillHeight)
        previous.symbolName = "chevron.left"
        previous.fontSize = 11
        previous.target = self
        previous.action = #selector(previousImage)
        previous.setAccessibilityLabel("上一项")
        controls.addSubview(previous)

        count.alignment = .center
        count.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        count.textColor = .labelColor
        let labelHeight = count.intrinsicContentSize.height
        count.frame = NSRect(x: 28, y: (footerSize.height - labelHeight) / 2, width: 56, height: labelHeight)
        controls.addSubview(count)

        next.frame = NSRect(x: 84, y: pillY, width: 24, height: pillHeight)
        next.symbolName = "chevron.right"
        next.fontSize = 11
        next.target = self
        next.action = #selector(nextImage)
        next.setAccessibilityLabel("下一项")
        controls.addSubview(next)

        multi.frame = NSRect(x: 110, y: pillY, width: 40, height: pillHeight)
        multi.title = "多选"
        multi.target = self
        multi.action = #selector(toggleSelectionMode)
        controls.addSubview(multi)

        copy.frame = NSRect(x: 152, y: pillY, width: 46, height: pillHeight)
        copy.title = "复制"
        copy.target = self
        copy.action = #selector(copyCurrentItem)
        controls.addSubview(copy)

        all.frame = NSRect(x: 200, y: pillY, width: 56, height: pillHeight)
        all.title = "查看全部"
        all.target = self
        all.action = #selector(viewAll)
        controls.addSubview(all)

        footerContainer = makeSurfaceContainer(frame: NSRect(x: 27, y: 188, width: 260, height: 34),
                                               cornerRadius: 17, content: controls)
        addSubview(footerContainer)

        // Undo capsule pill
        undo.title = "已移到废纸篓 · 撤销"
        undo.fontSize = 11.5
        undo.target = self
        undo.action = #selector(undoTrash)
        undo.setAccessibilityLabel("撤销移到废纸篓")
        undoContent.addSubview(undo)
        undoContainer = makeSurfaceContainer(frame: NSRect(x: 71, y: 142, width: 172, height: 32),
                                             cornerRadius: 16, content: undoContent)
        undoContainer.isHidden = true
        addSubview(undoContainer)

        // Multi-select drawer — same themed language with 3 unified action buttons
        selectionStrip.onChoose = { [weak self] index in self?.choose(index) }
        selectionStrip.onDragSelected = { [weak self] downEvent, dragPoint in
            self?.beginBatchDrag(mouseDownEvent: downEvent, atWindowPoint: dragPoint)
        }
        selectionStrip.thumbnailProvider = { [weak self] url in self?.thumbnail(for: url) }
        selectionContent.addSubview(selectionStrip)

        let actionY: CGFloat = 7
        let actionH: CGFloat = 26
        batchHandle.frame = NSRect(x: 6, y: actionY, width: 88, height: actionH)
        batchHandle.toolTip = "按住拖动已选原文件"
        batchHandle.onDrag = { [weak self] downEvent, dragPoint in
            self?.beginBatchDrag(mouseDownEvent: downEvent, atWindowPoint: dragPoint)
        }
        selectionContent.addSubview(batchHandle)

        batchCopy.frame = NSRect(x: 98, y: actionY, width: 76, height: actionH)
        batchCopy.title = "多选复制"
        batchCopy.fontSize = 11.5
        batchCopy.filledWhenEnabled = true
        batchCopy.target = self
        batchCopy.action = #selector(copySelectedItems)
        batchCopy.toolTip = "复制已选项目到剪贴板"
        selectionContent.addSubview(batchCopy)

        batchOpenFolder.frame = NSRect(x: 178, y: actionY, width: 76, height: actionH)
        batchOpenFolder.title = "打开文件夹"
        batchOpenFolder.fontSize = 11.5
        batchOpenFolder.filledWhenEnabled = true
        batchOpenFolder.target = self
        batchOpenFolder.action = #selector(viewAll)
        batchOpenFolder.toolTip = "在访达中打开当前分类文件夹"
        selectionContent.addSubview(batchOpenFolder)

        selectionContainer = makeSurfaceContainer(frame: NSRect(x: 27, y: 228, width: 260, height: 96),
                                                  cornerRadius: 16, content: selectionContent)
        selectionContainer.isHidden = true
        addSubview(selectionContainer)

        applySurfaceTheme()
        layoutControls()
    }

    private func makeSurfaceContainer(frame: NSRect, cornerRadius: CGFloat, content: NSView) -> NSView {
        content.removeFromSuperview()
        content.frame = NSRect(origin: .zero, size: frame.size)
        if surfaceTheme == .liquidGlass {
            if #available(macOS 26.0, *) {
                let glass = NSGlassEffectView(frame: frame)
                glass.cornerRadius = cornerRadius
                glass.contentView = content
                return glass
            }
            let backdrop = NSVisualEffectView(frame: frame)
            backdrop.material = .popover
            backdrop.blendingMode = .behindWindow
            backdrop.state = .active
            backdrop.wantsLayer = true
            backdrop.layer?.cornerRadius = cornerRadius
            backdrop.layer?.masksToBounds = true
            backdrop.addSubview(content)
            return backdrop
        }
        let container = MonochromeSurfaceView(frame: frame, cornerRadius: cornerRadius)
        container.addSubview(content)
        return container
    }

    private func applySurfaceTheme() {
        let bucketHidden = bucketBarContainer?.isHidden ?? true
        let bucketFrame = bucketBarContainer?.frame ?? NSRect(x: 27, y: 8, width: 260, height: 34)
        bucketBarContainer?.removeFromSuperview()
        bucketBarContainer = makeSurfaceContainer(frame: bucketFrame, cornerRadius: bucketFrame.height / 2, content: bucketBarContent)
        bucketBarContainer.isHidden = bucketHidden
        addSubview(bucketBarContainer)

        let footerFrame = footerContainer?.frame ?? NSRect(x: 27, y: 188, width: 260, height: 34)
        footerContainer?.removeFromSuperview()
        footerContainer = makeSurfaceContainer(frame: footerFrame, cornerRadius: 17, content: footerControls)
        addSubview(footerContainer)

        let selectionHidden = selectionContainer?.isHidden ?? true
        let selectionFrame = selectionContainer?.frame ?? NSRect(x: 27, y: 228, width: 260, height: 96)
        selectionContainer?.removeFromSuperview()
        selectionContainer = makeSurfaceContainer(frame: selectionFrame, cornerRadius: 16, content: selectionContent)
        selectionContainer.isHidden = selectionHidden
        addSubview(selectionContainer)

        let undoHidden = undoContainer?.isHidden ?? true
        let undoFrame = undoContainer?.frame ?? NSRect(x: 71, y: 142, width: 172, height: 32)
        undoContainer?.removeFromSuperview()
        undoContainer = makeSurfaceContainer(frame: undoFrame, cornerRadius: 16, content: undoContent)
        undoContainer.isHidden = undoHidden
        addSubview(undoContainer)

        for button in bucketButtons + [previous, next, multi, copy, all, undo, batchCopy, batchOpenFolder] {
            button.surfaceTheme = surfaceTheme
        }
        categoryIndicator.surfaceTheme = surfaceTheme
        selectionStrip.surfaceTheme = surfaceTheme
        batchHandle.surfaceTheme = surfaceTheme
        needsDisplay = true
    }

    private func layoutControls() {
        bucketBarContainer.isHidden = !showsCategoryBar
        footerContainer.frame = NSRect(x: card.minX, y: card.maxY + 6, width: card.width, height: 34)
        undoContainer.frame = NSRect(x: card.midX - 86, y: card.maxY - 40, width: 172, height: 32)
        selectionContainer.frame = NSRect(x: 27, y: 228 + topOffset, width: 260, height: 96)
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        updateHoverState(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        if isHoveringFrontCard {
            isHoveringFrontCard = false
            needsDisplay = true
        }
    }

    private func updateHoverState(at point: NSPoint) {
        let hovering = activeBucket == .videos && !isDraggingImage && frontCardContains(point)
        if hovering != isHoveringFrontCard {
            isHoveringFrontCard = hovering
            needsDisplay = true
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        if !images.isEmpty {
            addCursorRect(card, cursor: .openHand)
        }
    }

    override func keyDown(with event: NSEvent) {
        if isSelecting, event.keyCode == 53 {
            endSelection()
        } else {
            super.keyDown(with: event)
        }
    }

    func present(_ collection: ScreenshotCollection, at time: TimeInterval) {
        endSelection()
        syncBuckets(from: collection, prefer: collection.preferredBucket)
        index = 0
        beganOpening = time
        beganFlip = 0
        scrollDistance = 0
        didFinishScroll = false
        isHoveringFrontCard = false
        hideUndo()
        updateControls()
        prewarmThumbnails()
    }

    private func prewarmThumbnails() {
        let itemsToWarm: [StoredItem] = visibleBuckets.flatMap { bucket in
            Array((itemsByBucket[bucket] ?? []).prefix(3))
        }
        for item in itemsToWarm {
            loadThumbnailAsync(for: item)
        }
    }

    private func loadThumbnailAsync(for item: StoredItem) {
        guard thumbnailCache.object(forKey: item.url as NSURL) == nil,
              pendingThumbnails.insert(item.url).inserted else { return }
        Task { [weak self] in
            let image: NSImage?
            switch item.bucket {
            case .screenshots:
                image = await Task.detached(priority: .userInitiated) {
                    ScreenshotThumbnail.image(for: item.url, pixelLimit: 600)
                }.value ?? NSWorkspace.shared.icon(forFile: item.url.path)
            case .videos:
                image = await ScreenshotThumbnail.preview(for: item, pixelLimit: 600)
            case .files:
                image = await Task.detached(priority: .userInitiated) {
                    NSWorkspace.shared.icon(forFile: item.url.path)
                }.value
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.pendingThumbnails.remove(item.url)
                if let image {
                    self.thumbnailCache.setObject(image, forKey: item.url as NSURL)
                    self.needsDisplay = true
                }
            }
        }
    }

    private func syncBuckets(from collection: ScreenshotCollection, prefer: StorageBucket? = nil) {
        let hadBar = showsCategoryBar
        for bucket in StorageBucket.allCases {
            itemsByBucket[bucket] = collection.items(in: bucket)
        }
        visibleBuckets = collection.nonemptyBuckets
        if let prefer, visibleBuckets.contains(prefer) {
            activeBucket = prefer
        } else if !visibleBuckets.contains(activeBucket) {
            activeBucket = collection.preferredBucket ?? .screenshots
        }
        rebuildCategoryBar()
        layoutControls()
        if hadBar != showsCategoryBar {
            onLayoutSizeChanged?()
        }
    }

    private func rebuildCategoryBar() {
        bucketButtons.forEach { $0.removeFromSuperview() }
        bucketButtons.removeAll()
        categoryIndicator.removeFromSuperview()
        guard !visibleBuckets.isEmpty else { return }
        let insetX: CGFloat = 4
        let insetY: CGFloat = 4
        let gap: CGFloat = 2
        let availableWidth = bucketBarContent.bounds.width - insetX * 2 - gap * CGFloat(max(0, visibleBuckets.count - 1))
        let buttonWidth = availableWidth / CGFloat(visibleBuckets.count)
        let buttonHeight = bucketBarContent.bounds.height - insetY * 2

        categoryIndicator.surfaceTheme = surfaceTheme
        let activeIdx = visibleBuckets.firstIndex(of: activeBucket) ?? 0
        categoryIndicator.frame = NSRect(
            x: insetX + CGFloat(activeIdx) * (buttonWidth + gap),
            y: insetY,
            width: buttonWidth,
            height: buttonHeight
        )
        bucketBarContent.addSubview(categoryIndicator)

        for (idx, bucket) in visibleBuckets.enumerated() {
            let x = insetX + CGFloat(idx) * (buttonWidth + gap)
            let button = CapsulePillButton(frame: NSRect(x: x, y: insetY, width: buttonWidth, height: buttonHeight))
            let itemCount = itemsByBucket[bucket]?.count ?? 0
            button.title = "\(bucket.displayTitle) \(itemCount)"
            button.fontSize = 12
            button.tag = idx
            button.target = self
            button.action = #selector(bucketButtonClicked(_:))
            button.isSelectedPill = bucket == activeBucket
            button.drawsSelectionFill = false
            button.triggersOnMouseDown = true
            button.surfaceTheme = surfaceTheme
            bucketBarContent.addSubview(button)
            bucketButtons.append(button)
        }
    }

    @objc private func bucketButtonClicked(_ sender: NSButton) {
        let idx = sender.tag
        guard visibleBuckets.indices.contains(idx) else { return }
        let chosen = visibleBuckets[idx]
        guard chosen != activeBucket else { return }
        let oldIdx = visibleBuckets.firstIndex(of: activeBucket) ?? idx
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        endSelection()
        activeBucket = chosen
        index = 0
        flipDirection = idx > oldIdx ? 1 : -1
        beganFlip = ProcessInfo.processInfo.systemUptime
        isHoveringFrontCard = false
        for (i, button) in bucketButtons.enumerated() {
            button.isSelectedPill = visibleBuckets[safe: i] == activeBucket
        }
        if let targetButton = bucketButtons[safe: idx] {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                categoryIndicator.frame = targetButton.frame
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.22
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    categoryIndicator.animator().frame = targetButton.frame
                }
            }
        }
        updateControls()
    }

    func animate(at time: TimeInterval) {
        if let copyFeedbackUntil, time >= copyFeedbackUntil { resetCopyFeedback() }
        if let batchCopyFeedbackUntil, time >= batchCopyFeedbackUntil { resetBatchCopyFeedback() }
        if let undoFeedbackUntil, time >= undoFeedbackUntil { hideUndo() }
        if time - beganOpening < Self.openingDuration + 0.04 || time - beganFlip < 0.28 {
            needsDisplay = true
        }
    }

    private func updateControls(revealCurrent: Bool = false) {
        previous.isHidden = images.count < 2
        next.isHidden = images.count < 2
        copy.isEnabled = !images.isEmpty
        multi.isEnabled = isSelecting || images.count > 1
        multi.isSelectedPill = isSelecting
        all.toolTip = "在访达中打开\(activeBucket.folderTitle)"
        batchOpenFolder.toolTip = "在访达中打开\(activeBucket.folderTitle)"
        switch images.count {
        case 0: count.stringValue = activeBucket.emptyTitle
        case 1: count.stringValue = "1 \(activeBucket.unit)\(activeBucket.displayTitle)"
        default: count.stringValue = "\(index + 1) / \(images.count) \(activeBucket.unit)"
        }
        resetCopyFeedback()
        if isSelecting { updateSelectionControls(revealCurrent: revealCurrent) }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    @objc private func toggleSelectionMode() {
        if isSelecting {
            endSelection()
            return
        }
        guard images.count > 1 else { return }
        isSelecting = true
        multi.title = "完成"
        multi.isSelectedPill = true
        selectionContainer.isHidden = false
        updateSelectionControls(revealCurrent: true)
        onSelectionModeChanged?()
    }

    func endSelection() {
        guard isSelecting else { return }
        isSelecting = false
        selected.removeAll()
        multi.title = "多选"
        multi.isSelectedPill = false
        multi.isEnabled = images.count > 1
        selectionContainer.isHidden = true
        resetBatchCopyFeedback()
        onSelectionModeChanged?()
    }

    private func choose(_ position: Int) {
        guard isSelecting, let item = images[safe: position] else { return }
        if !selected.insert(item).inserted { selected.remove(item) }
        index = position
        updateControls()
    }

    private func updateSelectionControls(revealCurrent: Bool = false) {
        selectionStrip.update(images, selected: selected, current: index, revealCurrent: revealCurrent)
        let hasSelection = !selected.isEmpty
        batchHandle.isEnabled = hasSelection
        batchHandle.title = hasSelection ? "拖出 \(selected.count) \(activeBucket.unit)" : "点选拖出"
        batchHandle.setAccessibilityLabel(batchHandle.title)
        batchCopy.isEnabled = hasSelection
        if batchCopyFeedbackUntil == nil {
            batchCopy.title = hasSelection ? "复制 \(selected.count) \(activeBucket.unit)" : "多选复制"
        }
        batchCopy.setAccessibilityLabel(batchCopy.title)
        batchOpenFolder.isEnabled = true
        window?.invalidateCursorRects(for: batchHandle)
    }

    private func menuIcon(_ symbolName: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard frontCardContains(convert(event.locationInWindow, from: nil)),
              let current = images[safe: index] else { return nil }
        let menu = NSMenu()
        menu.delegate = self
        let copyItem = menu.addItem(withTitle: activeBucket.copyTitle, action: #selector(copyCurrentItem), keyEquivalent: "")
        copyItem.target = self
        copyItem.image = menuIcon("doc.on.doc")
        let revealItem = menu.addItem(withTitle: "在访达中打开\(activeBucket.folderTitle)", action: #selector(viewAll), keyEquivalent: "")
        revealItem.target = self
        revealItem.image = menuIcon("folder")
        menu.addItem(.separator())
        let trash = menu.addItem(withTitle: "移到废纸篓", action: #selector(trashItem(_:)), keyEquivalent: "")
        trash.target = self
        trash.image = menuIcon("trash")
        trash.representedObject = current
        return menu
    }

    func menuWillOpen(_ menu: NSMenu) { isMenuOpen = true }
    func menuDidClose(_ menu: NSMenu) { isMenuOpen = false }

    @objc private func trashItem(_ item: NSMenuItem) {
        guard let url = item.representedObject as? URL, !isDraggingImage else { return }
        onTrash?(url)
    }

    @objc private func undoTrash() { onUndoTrash?() }

    @objc private func viewAll() { onViewAll?(activeBucket) }

    func didTrash(_ url: URL, collection: ScreenshotCollection, canUndo: Bool) {
        thumbnailCache.removeObject(forKey: url as NSURL)
        pendingThumbnails.remove(url)
        selected.remove(url)
        pressed = nil
        let previousCurrent = images[safe: index]
        syncBuckets(from: collection)
        let remaining = images
        index = previousCurrent.flatMap { remaining.firstIndex(of: $0) } ?? (index < remaining.count ? index : 0)
        isHoveringFrontCard = false
        updateControls()
        if canUndo {
            undoFeedbackUntil = ProcessInfo.processInfo.systemUptime + 8
            undoContainer.isHidden = false
        }
    }

    func didRestore(_ url: URL, bucket: StorageBucket, collection: ScreenshotCollection) {
        let previousBucket = activeBucket
        syncBuckets(from: collection, prefer: bucket)
        if activeBucket != previousBucket {
            selected.removeAll()
        }
        index = images.firstIndex(of: url) ?? 0
        hideUndo()
        updateControls()
        prewarmThumbnails()
    }

    private func hideUndo() {
        undoFeedbackUntil = nil
        undoContainer.isHidden = true
    }

    @objc private func copyCurrentItem() {
        guard let current = images[safe: index] else { return }
        let copied: Bool
        switch activeBucket {
        case .screenshots:
            copied = ScreenshotClipboard.copyImage(at: current, to: .general)
        case .videos, .files:
            copied = ScreenshotClipboard.copyFile(at: current, to: .general)
        }
        let feedback = copied ? "已复制" : "复制失败"
        copy.title = feedback
        copy.setAccessibilityLabel(feedback)
        copyFeedbackUntil = ProcessInfo.processInfo.systemUptime + 1.4
    }

    @objc private func copySelectedItems() {
        let urls = images.filter { selected.contains($0) }
        guard !urls.isEmpty else { return }
        let copied: Bool
        if urls.count == 1, activeBucket == .screenshots {
            copied = ScreenshotClipboard.copyImage(at: urls[0], to: .general)
        } else {
            copied = ScreenshotClipboard.copyFiles(urls, to: .general)
        }
        let feedback = copied ? "已复制" : "复制失败"
        batchCopy.title = feedback
        batchCopy.setAccessibilityLabel(feedback)
        batchCopyFeedbackUntil = ProcessInfo.processInfo.systemUptime + 1.4
    }

    private func resetCopyFeedback() {
        copy.title = "复制"
        copy.toolTip = activeBucket.copyTitle
        copy.setAccessibilityLabel(activeBucket.copyTitle)
        copyFeedbackUntil = nil
    }

    private func resetBatchCopyFeedback() {
        batchCopyFeedbackUntil = nil
        let hasSelection = !selected.isEmpty
        batchCopy.title = hasSelection ? "复制 \(selected.count) \(activeBucket.unit)" : "多选复制"
        batchCopy.setAccessibilityLabel(batchCopy.title)
    }

    private func thumbnail(for url: URL) -> NSImage? {
        if let cached = thumbnailCache.object(forKey: url as NSURL) { return cached }
        if let item = currentItems.first(where: { $0.url == url }) {
            return thumbnail(for: item)
        }
        if let result = ScreenshotThumbnail.image(for: url, pixelLimit: 600) {
            thumbnailCache.setObject(result, forKey: url as NSURL)
            return result
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func thumbnail(for item: StoredItem) -> NSImage? {
        if let cached = thumbnailCache.object(forKey: item.url as NSURL) { return cached }
        loadThumbnailAsync(for: item)
        return nil
    }

    @objc private func previousImage() { flip(-1) }
    @objc private func nextImage() { flip(1) }

    private func flip(_ direction: Int) {
        guard images.count > 1, !isDraggingImage else { return }
        index = (index + direction + images.count) % images.count
        beganFlip = ProcessInfo.processInfo.systemUptime
        flipDirection = direction
        updateControls(revealCurrent: true)
    }

    override func scrollWheel(with event: NSEvent) {
        let delta = event.scrollingDeltaX
        guard abs(delta) > abs(event.scrollingDeltaY), event.momentumPhase.isEmpty else { return }
        if event.phase.contains(.began) || event.timestamp - lastScroll > 0.16 {
            scrollDistance = 0
            didFinishScroll = false
        }
        lastScroll = event.timestamp
        guard !didFinishScroll else { return }
        scrollDistance += delta
        if abs(scrollDistance) >= (event.hasPreciseScrollingDeltas ? 26 : 1) {
            flip(scrollDistance > 0 ? -1 : 1)
            didFinishScroll = true
        }
    }

    private func openCurrentItem() {
        guard let current = images[safe: index] else { return }
        NSWorkspace.shared.open(current)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if frontCardContains(point), let image = images[safe: index] {
            pressed = (point, image, event)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let pressed else { return }
        self.pressed = nil
        if !isDraggingImage, pressed.image == images[safe: index],
           frontCardContains(convert(event.locationInWindow, from: nil)) {
            openCurrentItem()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressed, !isDraggingImage else { return }
        let location = convert(event.locationInWindow, from: nil)
        guard hypot(location.x - pressed.point.x, location.y - pressed.point.y) >= 4 else { return }
        self.pressed = nil
        if isSelecting, !selected.isEmpty {
            beginBatchDrag(mouseDownEvent: pressed.downEvent, atWindowPoint: event.locationInWindow)
            return
        }
        let preview = thumbnail(for: pressed.image) ?? NSWorkspace.shared.icon(forFile: pressed.image.path)
        let item = NSDraggingItem(pasteboardWriter: pressed.image as NSURL)
        let previewRect = fitted(preview.size, in: NSRect(x: location.x - 63, y: location.y - 42,
                                                         width: 126, height: 84))
        item.setDraggingFrame(previewRect, contents: preview)
        isDraggingImage = true
        isHoveringFrontCard = false
        beginDraggingSession(with: [item], event: pressed.downEvent, source: self)
    }

    private func beginBatchDrag(mouseDownEvent: NSEvent, atWindowPoint windowPoint: NSPoint) {
        guard isSelecting, !isDraggingImage, !selected.isEmpty else { return }
        let urls = images.filter { selected.contains($0) }
        let available = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        if available.count != urls.count {
            selected = Set(available)
            updateSelectionControls()
        }
        guard !available.isEmpty else { return }
        let location = convert(windowPoint, from: nil)
        let fallbackPreview = thumbnail(for: available[0]) ?? NSWorkspace.shared.icon(forFile: available[0].path)
        let items = available.enumerated().map { index, url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let preview = index < 3 ? (thumbnail(for: url) ?? NSWorkspace.shared.icon(forFile: url.path)) : fallbackPreview
            let offset = CGFloat(max(0, 2 - index)) * 7
            let rect = NSRect(x: location.x - 51 + offset, y: location.y - 35 + offset,
                              width: 102, height: 70)
            item.setDraggingFrame(fitted(preview.size, in: rect), contents: preview)
            return item
        }
        isDraggingBatch = true
        isDraggingImage = true
        isHoveringFrontCard = false
        let session = beginDraggingSession(with: items, event: mouseDownEvent, source: self)
        session.draggingFormation = .pile
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDraggingImage = false
        let wasBatch = isDraggingBatch
        isDraggingBatch = false
        if wasBatch && !operation.isEmpty {
            endSelection()
            onBatchDropCompleted?()
        }
    }

    private func fitted(_ size: NSSize, in bounds: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        return NSRect(x: bounds.midX - size.width * scale / 2, y: bounds.midY - size.height * scale / 2,
                      width: size.width * scale, height: size.height * scale)
    }

    private func frontCardContains(_ point: NSPoint) -> Bool {
        guard !images.isEmpty,
              let transform = cardTransform(depth: 0, visible: min(3, images.count),
                                            now: ProcessInfo.processInfo.systemUptime,
                                            reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion),
              let inverse = transform.inverted() else { return false }
        return cardFace.contains(inverse.transform(point))
    }

    private func cardTransform(depth: Int, visible: Int, now: TimeInterval,
                               reducedMotion: Bool) -> AffineTransform? {
        // The back card arrives first, then the middle and the front.
        let delay = Double(visible - 1 - depth) * 0.065
        let fraction = reducedMotion ? 1 : min(1, max(0, (now - beganOpening - delay) / 0.205))
        guard fraction > 0 else { return nil }
        let f = CGFloat(1 - pow(1 - fraction, 3))
        let flipT = min(1, max(0, (now - beganFlip) / 0.24))
        let flipEase = CGFloat(pow(1 - flipT, 3))
        let wobble = !reducedMotion && flipT < 1
            ? CGFloat(flipDirection) * (depth == 0 ? 26 : CGFloat(max(8, 22 - depth * 6))) * flipEase : 0
        let placement = stackStyle.placement(depth: depth, visible: visible)
        let scale = 0.68 + 0.32 * f - CGFloat(depth) * 0.02
        let cosine = cos(placement.angle * f) * scale
        let sine = sin(placement.angle * f) * scale
        let flyOffset: CGFloat = opensToLeft ? 106 : -106
        return AffineTransform(m11: cosine, m12: sine, m21: -sine, m22: cosine,
                               tX: card.midX + placement.x + (1 - f) * flyOffset + wobble,
                               tY: card.midY + placement.y + (1 - f) * 32)
    }

    private func drawVideoPlayBadge(in frame: NSRect) {
        let diameter: CGFloat = 46
        let badge = NSRect(x: frame.midX - diameter / 2, y: frame.midY - diameter / 2,
                           width: diameter, height: diameter)
        NSColor.black.withAlphaComponent(0.54).setFill()
        NSBezierPath(ovalIn: badge).fill()
        NSColor.white.withAlphaComponent(0.85).setStroke()
        let ring = NSBezierPath(ovalIn: badge.insetBy(dx: 0.75, dy: 0.75))
        ring.lineWidth = 1.2
        ring.stroke()

        let triangle = NSBezierPath()
        let leftX = badge.midX - 6
        let rightX = badge.midX + 10
        let halfH: CGFloat = 9.5
        triangle.move(to: NSPoint(x: leftX, y: badge.midY - halfH))
        triangle.line(to: NSPoint(x: rightX, y: badge.midY))
        triangle.line(to: NSPoint(x: leftX, y: badge.midY + halfH))
        triangle.close()
        NSColor.white.setFill()
        triangle.fill()
    }

    private func drawFileCard(_ item: StoredItem, in frame: NSRect) {
        let icon = thumbnail(for: item) ?? NSWorkspace.shared.icon(forFile: item.url.path)
        let iconSize: CGFloat = 72
        let iconRect = NSRect(x: frame.midX - iconSize / 2, y: frame.minY + 22,
                              width: iconSize, height: iconSize)
        icon.draw(in: iconRect, from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: nil)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingMiddle
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
        let labelRect = NSRect(x: frame.minX + 16, y: iconRect.maxY + 10,
                               width: frame.width - 32, height: 36)
        (item.filename as NSString).draw(with: labelRect,
                                         options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                         attributes: attributes)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using: .copy)
        let now = ProcessInfo.processInfo.systemUptime
        let items = currentItems
        let visible = min(3, items.count)
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if visible == 0 {
            NSColor.windowBackgroundColor.setFill()
            NSBezierPath(roundedRect: card, xRadius: 11, yRadius: 11).fill()
        }

        for depth in (0..<visible).reversed() {
            let item = items[(index + depth) % items.count]
            guard let transform = cardTransform(depth: depth, visible: visible, now: now,
                                                reducedMotion: reducedMotion) else { continue }
            NSGraphicsContext.saveGraphicsState()
            (transform as NSAffineTransform).concat()

            let frame = cardFace
            let shape = NSBezierPath(roundedRect: frame, xRadius: 11, yRadius: 11)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
            shadow.shadowBlurRadius = 9
            shadow.shadowOffset = NSSize(width: 0, height: -4)
            shadow.set()
            NSColor.windowBackgroundColor.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
            shape.addClip()

            switch item.bucket {
            case .screenshots:
                if let image = thumbnail(for: item) {
                    let rect = fitted(image.size, in: frame.insetBy(dx: 5, dy: 5))
                    image.draw(in: rect, from: .zero, operation: .sourceOver,
                               fraction: 1, respectFlipped: true, hints: nil)
                }
            case .videos:
                if let image = thumbnail(for: item) {
                    let rect = fitted(image.size, in: frame.insetBy(dx: 5, dy: 5))
                    image.draw(in: rect, from: .zero, operation: .sourceOver,
                               fraction: 1, respectFlipped: true, hints: nil)
                } else {
                    let icon = NSWorkspace.shared.icon(forFile: item.url.path)
                    let rect = fitted(icon.size, in: frame.insetBy(dx: 50, dy: 34))
                    icon.draw(in: rect, from: .zero, operation: .sourceOver,
                              fraction: 0.7, respectFlipped: true, hints: nil)
                }
                if depth == 0 && isHoveringFrontCard && !isDraggingImage {
                    drawVideoPlayBadge(in: frame)
                }
            case .files:
                drawFileCard(item, in: frame)
            }

            NSColor.separatorColor.setStroke()
            shape.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

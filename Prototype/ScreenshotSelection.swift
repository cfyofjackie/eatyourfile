import AppKit

final class ScreenshotSelectionStrip: NSScrollView {
    private let itemWidth: CGFloat = 44
    private let step: CGFloat = 50
    private let thumbnails = NSView()
    private var screenshots: [URL] = []
    private var selected: Set<URL> = []
    private var current = 0
    private var buttons: [Int: SelectionThumbnail] = [:]
    var surfaceTheme: PetSurfaceTheme = .monochrome {
        didSet {
            buttons.values.forEach {
                $0.surfaceTheme = surfaceTheme
                $0.needsDisplay = true
            }
        }
    }
    var onChoose: ((Int) -> Void)?
    var onDragSelected: ((NSEvent, NSPoint) -> Void)?
    var thumbnailProvider: ((URL) -> NSImage?)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        drawsBackground = false
        hasHorizontalScroller = true
        scrollerStyle = .overlay
        autohidesScrollers = true
        horizontalScrollElasticity = .none
        verticalScrollElasticity = .none
        documentView = thumbnails
        setAccessibilityLabel("选择要拖出的截图")
    }

    required init?(coder: NSCoder) { nil }

    func update(_ urls: [URL], selected: Set<URL>, current: Int, revealCurrent: Bool = false) {
        if screenshots != urls {
            buttons.values.forEach { $0.removeFromSuperview() }
            buttons.removeAll()
            screenshots = urls
            thumbnails.setFrameSize(NSSize(width: max(bounds.width, CGFloat(urls.count - 1) * step + itemWidth),
                                          height: bounds.height))
        }
        self.selected = selected
        self.current = current
        if revealCurrent, urls.indices.contains(current) {
            thumbnails.scrollToVisible(NSRect(x: CGFloat(current) * step, y: 0,
                                               width: itemWidth, height: bounds.height))
        }
        updateVisibleButtons()
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        updateVisibleButtons()
    }

    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) >= abs(event.scrollingDeltaY) {
            super.scrollWheel(with: event)
            return
        }
        let maxX = max(0, thumbnails.frame.width - contentView.bounds.width)
        let x = max(0, min(maxX, contentView.bounds.origin.x + event.scrollingDeltaY))
        contentView.scroll(to: NSPoint(x: x, y: 0))
        reflectScrolledClipView(contentView)
    }

    private func updateVisibleButtons() {
        let visible = contentView.documentVisibleRect
        let first = max(0, Int(floor(visible.minX / step)))
        let end = min(screenshots.count, Int(ceil(visible.maxX / step)))
        let range = first..<max(first, end)
        for index in Array(buttons.keys) where !range.contains(index) {
            buttons.removeValue(forKey: index)?.removeFromSuperview()
        }
        for index in range {
            let url = screenshots[index]
            let button: SelectionThumbnail
            if let existing = buttons[index] {
                button = existing
            } else {
                button = SelectionThumbnail(frame: NSRect(x: CGFloat(index) * step, y: 1, width: itemWidth, height: 44))
                button.tag = index
                button.target = self
                button.action = #selector(choose(_:))
                button.setButtonType(.pushOnPushOff)
                button.isBordered = false
                button.surfaceTheme = surfaceTheme
                button.onDragWhenSelected = { [weak self] downEvent, dragPoint in
                    self?.onDragSelected?(downEvent, dragPoint)
                }
                button.image = thumbnailProvider?(url)
                    ?? ScreenshotThumbnail.image(for: url, pixelLimit: 120)
                    ?? NSWorkspace.shared.icon(forFile: url.path)
                thumbnails.addSubview(button)
                buttons[index] = button
            }
            button.state = selected.contains(url) ? .on : .off
            button.isCurrent = index == current
            window?.invalidateCursorRects(for: button)
            let state = button.state == .on ? "已选" : "未选"
            button.setAccessibilityLabel("第 \(index + 1) 张截图，\(state)")
        }
    }

    @objc private func choose(_ sender: NSButton) { onChoose?(sender.tag) }
}

private final class SelectionThumbnail: NSButton {
    var isCurrent = false { didSet { needsDisplay = true } }
    var surfaceTheme: PetSurfaceTheme = .monochrome
    var onDragWhenSelected: ((NSEvent, NSPoint) -> Void)?
    private var mouseDownEvent: NSEvent?
    private var didStartDrag = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        if state == .on {
            addCursorRect(bounds, cursor: .openHand)
        }
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard state == .on, let downEvent = mouseDownEvent, !didStartDrag else { return }
        let dx = event.locationInWindow.x - downEvent.locationInWindow.x
        let dy = event.locationInWindow.y - downEvent.locationInWindow.y
        guard hypot(dx, dy) >= 4 else { return }
        didStartDrag = true
        mouseDownEvent = nil
        onDragWhenSelected?(downEvent, event.locationInWindow)
    }

    override func mouseUp(with event: NSEvent) {
        let wasDrag = didStartDrag
        didStartDrag = false
        mouseDownEvent = nil
        guard !wasDrag else { return }
        let local = convert(event.locationInWindow, from: nil)
        if bounds.contains(local), let action {
            sendAction(action, to: target)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
        NSColor.controlBackgroundColor.setFill()
        border.fill()
        if let image, image.size.width > 0, image.size.height > 0 {
            let scale = min((bounds.width - 8) / image.size.width, (bounds.height - 8) / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            image.draw(in: NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                                  width: width, height: height))
        }
        let selected = state == .on
        (selected ? NSColor.labelColor : (isCurrent ? NSColor.secondaryLabelColor : .separatorColor)).setStroke()
        border.lineWidth = selected ? 2 : 1
        border.stroke()
        if selected {
            let mark = NSRect(x: bounds.maxX - 17, y: bounds.minY + 3, width: 14, height: 14)
            NSColor.labelColor.setFill()
            NSBezierPath(ovalIn: mark).fill()
            let path = NSBezierPath()
            let down: CGFloat = isFlipped ? 1 : -1
            path.move(to: NSPoint(x: mark.minX + 3.5, y: mark.midY))
            path.line(to: NSPoint(x: mark.minX + 6, y: mark.midY + 2.5 * down))
            path.line(to: NSPoint(x: mark.maxX - 3, y: mark.midY - 3 * down))
            path.lineWidth = 1.4
            NSColor.windowBackgroundColor.setStroke()
            path.stroke()
        }
    }
}

final class ScreenshotBatchHandle: NSView {
    var title: String { didSet { needsDisplay = true } }
    var isEnabled: Bool = false {
        didSet {
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }
    var surfaceTheme: PetSurfaceTheme = .monochrome { didSet { needsDisplay = true } }
    private var mouseDownEvent: NSEvent?
    private var isHovered = false
    private var isPressed = false
    var onDrag: ((NSEvent, NSPoint) -> Void)?

    init(title: String) {
        self.title = title
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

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

    override func resetCursorRects() {
        if isEnabled { addCursorRect(bounds, cursor: isPressed ? .closedHand : .openHand) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        mouseDownEvent = event
        isPressed = true
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let downEvent = mouseDownEvent, isEnabled else { return }
        let dx = event.locationInWindow.x - downEvent.locationInWindow.x
        let dy = event.locationInWindow.y - downEvent.locationInWindow.y
        guard hypot(dx, dy) >= 3.5 else { return }
        mouseDownEvent = nil
        isPressed = false
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        onDrag?(downEvent, event.locationInWindow)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
        if isPressed {
            isPressed = false
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let pill = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
        let color: NSColor
        if isEnabled {
            if surfaceTheme == .monochrome {
                let fill = isDark
                    ? NSColor(white: isPressed ? 0.84 : (isHovered ? 0.98 : 0.92), alpha: 1)
                    : NSColor(white: isPressed ? 0.24 : (isHovered ? 0.18 : 0.12), alpha: 1)
                fill.setFill()
                color = isDark ? NSColor(white: 0.08, alpha: 1) : .white
            } else {
                NSColor.labelColor.withAlphaComponent(isPressed ? 0.22 : (isHovered ? 0.16 : 0.10)).setFill()
                color = .labelColor
            }
            path.fill()
        } else {
            NSColor.labelColor.withAlphaComponent(0.04).setFill()
            path.fill()
            color = .tertiaryLabelColor
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: isEnabled ? .semibold : .medium),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let text = title as NSString
        let size = text.size(withAttributes: attributes)
        let textRect = NSRect(x: pill.minX + 6, y: pill.midY - size.height / 2,
                              width: pill.width - 12, height: size.height)
        text.draw(in: textRect, withAttributes: attributes)
    }
}

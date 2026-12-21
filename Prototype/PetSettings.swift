import AppKit
import Carbon
import SwiftUI

private extension PetShortcut {
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        var label = ""
        for (flag, mask, glyph) in [
            (NSEvent.ModifierFlags.control, controlKey, "⌃"),
            (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")
        ] where flags.contains(flag) {
            modifiers |= UInt32(mask)
            label += glyph
        }
        guard modifiers != 0, let key = Self.keyLabel(for: event) else { return nil }
        self.keyCode = UInt32(event.keyCode)
        self.modifiers = modifiers
        self.label = label + key
    }

    private static func keyLabel(for event: NSEvent) -> String? {
        switch Int(event.keyCode) {
        case kVK_Space: return "空格"
        case kVK_Return, kVK_ANSI_KeypadEnter: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Escape: return "Esc"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default:
            guard let value = event.charactersIgnoringModifiers, let scalar = value.unicodeScalars.first else {
                return nil
            }
            let key = Int(scalar.value)
            if (NSF1FunctionKey...NSF20FunctionKey).contains(key) { return "F\(key - NSF1FunctionKey + 1)" }
            return key < NSF1FunctionKey && !CharacterSet.controlCharacters.contains(scalar) ? value.uppercased() : nil
        }
    }
}

private final class SettingsWindow: NSWindow {
    var onRecord: ((NSEvent) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, let onRecord {
            onRecord(event)
            return true
        }
        if event.type == .keyDown,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let onRecord {
            onRecord(event)
            return
        }
        super.sendEvent(event)
    }
}

final class PetSettings: NSObject, NSWindowDelegate {
    private let preferences: PetPreferences
    private let hotKey = GlobalPasteShortcut()
    private let onPaste: () -> Void
    private let onOpenFolder: () -> Void
    private let onStackStyleChange: (ScreenshotStackStyle) -> Void
    private let onIdlePreview: () -> Void
    private let onThemeChange: (PetSurfaceTheme) -> Void
    private let screenshotCountProvider: () -> Int
    private let updater: AppUpdater
    private var shortcut: PetShortcut?
    private var shortcutAvailable = true
    private var settingsWindow: SettingsWindow?
    private let model: PetSettingsModel

    private(set) var hoverDelay: TimeInterval = 0.30
    private(set) var stackStyle: ScreenshotStackStyle = .staggered
    private(set) var idleAnimationsEnabled = true
    private(set) var surfaceTheme: PetSurfaceTheme = .monochrome
    private(set) var pickerStyle: PetPickerStyle = .rulerWheel

    init(
        defaults: UserDefaults = .standard,
        updater: AppUpdater,
        onPaste: @escaping () -> Void,
        onOpenFolder: @escaping () -> Void,
        onStackStyleChange: @escaping (ScreenshotStackStyle) -> Void,
        onIdlePreview: @escaping () -> Void,
        onThemeChange: @escaping (PetSurfaceTheme) -> Void = { _ in },
        screenshotCountProvider: @escaping () -> Int = { 0 }
    ) {
        preferences = PetPreferences(defaults: defaults)
        self.updater = updater
        self.onPaste = onPaste
        self.onOpenFolder = onOpenFolder
        self.onStackStyleChange = onStackStyleChange
        self.onIdlePreview = onIdlePreview
        self.onThemeChange = onThemeChange
        self.screenshotCountProvider = screenshotCountProvider

        let savedHoverMs = preferences.hoverMilliseconds
        let savedStackStyle = ScreenshotStackStyle(rawValue: preferences.stackStyleValue) ?? .staggered
        let savedIdle = preferences.idleAnimationsEnabled
        let savedTheme = preferences.surfaceTheme
        let savedPicker = preferences.pickerStyle
        let savedShortcut = preferences.shortcut

        hoverDelay = Double(savedHoverMs) / 1000
        stackStyle = savedStackStyle
        idleAnimationsEnabled = savedIdle
        surfaceTheme = savedTheme
        pickerStyle = savedPicker
        shortcut = savedShortcut

        var available = true
        if let savedShortcut {
            available = hotKey.set(savedShortcut)
        }
        shortcutAvailable = available

        model = PetSettingsModel(
            shortcutLabel: savedShortcut?.label,
            shortcutAvailable: available,
            hoverMilliseconds: savedHoverMs,
            stackStyle: savedStackStyle,
            idleAnimationsEnabled: savedIdle,
            surfaceTheme: savedTheme,
            pickerStyle: savedPicker
        )

        super.init()

        bindModel()

        hotKey.onInvoke = { [weak self] in
            guard let self else { return }
            if self.settingsWindow?.onRecord != nil {
                self.endRecording()
            } else {
                self.onPaste()
            }
        }
    }

    private func bindModel() {
        model.onBeginRecording = { [weak self] in self?.beginRecording() }
        model.onClearShortcut = { [weak self] in self?.clearShortcut() }
        model.onHoverMillisecondsChange = { [weak self] milliseconds in
            guard let self else { return }
            self.hoverDelay = Double(milliseconds) / 1000
            self.preferences.hoverMilliseconds = milliseconds
        }
        model.onStackStyleChange = { [weak self] style in
            guard let self else { return }
            self.stackStyle = style
            self.preferences.stackStyleValue = style.rawValue
            self.onStackStyleChange(style)
        }
        model.onIdleAnimationsChange = { [weak self] enabled in
            guard let self else { return }
            self.idleAnimationsEnabled = enabled
            self.preferences.idleAnimationsEnabled = enabled
        }
        model.onPreviewIdle = { [weak self] in self?.onIdlePreview() }
        model.onOpenFolder = { [weak self] in self?.onOpenFolder() }
        model.onSurfaceThemeChange = { [weak self] theme in
            guard let self else { return }
            self.surfaceTheme = theme
            self.preferences.surfaceTheme = theme
            self.onThemeChange(theme)
        }
        model.onPickerStyleChange = { [weak self] style in
            guard let self else { return }
            self.pickerStyle = style
            self.preferences.pickerStyle = style
        }
    }

    func show() {
        model.screenshotCount = screenshotCountProvider()
        let window = settingsWindow ?? makeWindow()
        settingsWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) { endRecording() }

    private func makeWindow() -> SettingsWindow {
        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 492, height: 612),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "设置"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: PetSettingsView(model: model, updater: updater))
        window.center()
        updateShortcutControls()
        return window
    }

    private func updateShortcutControls() {
        model.shortcutLabel = shortcut?.label
        model.shortcutAvailable = shortcutAvailable
        model.isRecordingShortcut = settingsWindow?.onRecord != nil
        if !model.isRecordingShortcut {
            model.shortcutNote = shortcutAvailable
                ? "设置后可在其他应用中直接收下剪贴板图片。"
                : "原快捷键不可用，请重新设置。"
        }
    }

    private func beginRecording() {
        guard let window = settingsWindow else { return }
        if window.onRecord != nil {
            endRecording()
            return
        }
        model.isRecordingShortcut = true
        model.shortcutNote = "请按下修饰键与普通按键的组合（按 Esc 取消）。"
        window.onRecord = { [weak self] event in self?.recordShortcut(event) }
    }

    private func recordShortcut(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == kVK_Escape, modifiers.isEmpty {
            endRecording()
            return
        }
        guard let shortcut = PetShortcut(event: event) else {
            model.shortcutNote = "请同时按下修饰键和一个普通按键。"
            return
        }
        guard hotKey.set(shortcut) else {
            model.shortcutNote = "无法注册这个快捷键，请换一个组合。"
            return
        }
        self.shortcut = shortcut
        shortcutAvailable = true
        preferences.shortcut = shortcut
        endRecording()
    }

    private func endRecording() {
        settingsWindow?.onRecord = nil
        updateShortcutControls()
    }

    private func clearShortcut() {
        hotKey.set(nil)
        shortcut = nil
        shortcutAvailable = true
        preferences.shortcut = nil
        endRecording()
    }
}

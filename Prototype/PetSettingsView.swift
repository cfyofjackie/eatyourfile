import AppKit
import SwiftUI

// Keep using SwiftUI's state property wrapper when building with SDKs that also provide a State macro.
private typealias ViewState<Value> = SwiftUI.State<Value>

final class PetSettingsModel: ObservableObject {
    @Published var shortcutLabel: String?
    @Published var isRecordingShortcut = false
    @Published var shortcutNote = ""
    @Published var shortcutAvailable = true
    @Published var hoverMilliseconds: Int
    @Published var stackStyle: ScreenshotStackStyle
    @Published var idleAnimationsEnabled: Bool
    @Published var surfaceTheme: PetSurfaceTheme
    @Published var pickerStyle: PetPickerStyle
    @Published var screenshotCount: Int = 0

    var onBeginRecording: () -> Void = {}
    var onClearShortcut: () -> Void = {}
    var onHoverMillisecondsChange: (Int) -> Void = { _ in }
    var onStackStyleChange: (ScreenshotStackStyle) -> Void = { _ in }
    var onIdleAnimationsChange: (Bool) -> Void = { _ in }
    var onPreviewIdle: () -> Void = {}
    var onOpenFolder: () -> Void = {}
    var onSurfaceThemeChange: (PetSurfaceTheme) -> Void = { _ in }
    var onPickerStyleChange: (PetPickerStyle) -> Void = { _ in }

    init(
        shortcutLabel: String?,
        shortcutAvailable: Bool,
        hoverMilliseconds: Int,
        stackStyle: ScreenshotStackStyle,
        idleAnimationsEnabled: Bool,
        surfaceTheme: PetSurfaceTheme,
        pickerStyle: PetPickerStyle
    ) {
        self.shortcutLabel = shortcutLabel
        self.shortcutAvailable = shortcutAvailable
        self.hoverMilliseconds = hoverMilliseconds
        self.stackStyle = stackStyle
        self.idleAnimationsEnabled = idleAnimationsEnabled
        self.surfaceTheme = surfaceTheme
        self.pickerStyle = pickerStyle
        self.shortcutNote = shortcutAvailable
            ? "设置后可在其他应用中直接收下剪贴板图片。"
            : "原快捷键不可用，请重新设置。"
    }
}

struct PetSettingsView: View {
    @ObservedObject var model: PetSettingsModel
    @ObservedObject var updater: AppUpdater
    @Environment(\.colorScheme) private var colorScheme

    private var isGlass: Bool { model.surfaceTheme == .liquidGlass }
    private var isWheel: Bool { model.pickerStyle != .nativeMenu }

    private var hoverDelayOptions: [WheelOption<Int>] {
        let majorStops: Set<Int> = [200, 500, 800]
        return PetPreferences.hoverDelays.map { ms in
            WheelOption(
                value: ms,
                buttonTitle: "\(ms) ms",
                displayValue: "\(ms)",
                unit: "ms",
                isMajor: majorStops.contains(ms)
            )
        }
    }

    private var statusText: String {
        if model.screenshotCount > 0 {
            return "已暂存 \(model.screenshotCount) 项"
        }
        return "拖入截图、视频或文件即可投喂"
    }

    private var statusDotColor: Color {
        if !model.shortcutAvailable { return .orange }
        return isGlass ? .green : Color(red: 0.92, green: 0.74, blue: 0.14)
    }

    var body: some View {
        ZStack {
            windowBackdrop
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                headerBar
                    .padding(.horizontal, 22)
                    .padding(.top, 34)
                    .padding(.bottom, 14)

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 14) {
                        if updater.state.hasActionableUpdate {
                            updateBanner
                        }
                        shortcutSection
                        petSection
                        screenshotAndAppearanceSection
                        updateSection
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 2)
                    .padding(.bottom, 18)
                }

                Rectangle()
                    .fill(dividerColor)
                    .frame(height: 1)

                HStack {
                    Text("设置会自动保存")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isWheel {
                        Text("点击右侧胶囊弹出磁吸滚轮，支持上下滑动")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(footerBackground)
            }
        }
        .frame(width: 492, height: 612)
    }

    // MARK: - Surfaces

    @ViewBuilder
    private var windowBackdrop: some View {
        if isGlass {
            PetGlassWindowBackdropView()
        } else {
            colorScheme == .dark ? Color(white: 0.07) : Color(white: 0.965)
        }
    }

    private var dividerColor: Color {
        if isGlass {
            return colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
        }
        return colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    private var footerBackground: Color {
        if isGlass {
            return colorScheme == .dark ? Color.black.opacity(0.14) : Color.white.opacity(0.22)
        }
        return colorScheme == .dark ? Color(white: 0.09) : Color(white: 0.985)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            PetAvatarBadge(isGlass: isGlass)

            VStack(alignment: .leading, spacing: 3) {
                Text("DS 娘 · 截图桌宠")
                    .font(.system(size: 15, weight: .semibold))
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text(statusText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: 8)
        }
    }

    // MARK: - Sections

    private var shortcutSection: some View {
        PetCardSection("快捷键", isGlass: isGlass) {
            PetSettingsRow(
                "收下剪贴板图片",
                subtitle: model.shortcutNote
            ) {
                HStack(spacing: 7) {
                    ShortcutRecorderPill(
                        title: model.isRecordingShortcut
                            ? "按下组合键…"
                            : (model.shortcutLabel ?? "设置快捷键…"),
                        isRecording: model.isRecordingShortcut,
                        hasShortcut: model.shortcutLabel != nil,
                        isGlass: isGlass,
                        action: { model.onBeginRecording() }
                    )
                    PetActionButton("清除", isGlass: isGlass) {
                        model.onClearShortcut()
                    }
                    .disabled(model.shortcutLabel == nil)
                }
                .frame(minHeight: 26)
            }
        }
    }

    private var petSection: some View {
        PetCardSection("桌宠交互", isGlass: isGlass) {
            PetSettingsRow(
                "悬停展开延迟",
                subtitle: "鼠标停留在桌宠上后展开截图栈的等待时间。"
            ) {
                PetUnifiedOptionPicker(
                    options: hoverDelayOptions,
                    selection: Binding(
                        get: { model.hoverMilliseconds },
                        set: { newValue in
                            model.hoverMilliseconds = newValue
                            model.onHoverMillisecondsChange(newValue)
                        }
                    ),
                    interactionStyle: model.pickerStyle,
                    isGlass: isGlass,
                    wheelWidth: 112
                )
            }

            PetCardDivider(isGlass: isGlass)

            PetSettingsRow(
                "空闲待机动画",
                subtitle: "空闲约 3–5 秒后触发，之后每隔 5 秒播放一次。"
            ) {
                HStack(spacing: 10) {
                    PetActionButton("预览", isGlass: isGlass) {
                        model.onPreviewIdle()
                    }
                    .disabled(!model.idleAnimationsEnabled)

                    PetToggle(
                        isOn: Binding(
                            get: { model.idleAnimationsEnabled },
                            set: { newValue in
                                model.idleAnimationsEnabled = newValue
                                model.onIdleAnimationsChange(newValue)
                            }
                        ),
                        isGlass: isGlass
                    )
                }
                .frame(minHeight: 26)
            }
        }
    }

    private var screenshotAndAppearanceSection: some View {
        PetCardSection("截图与外观", isGlass: isGlass) {
            PetSettingsRow(
                "界面外观",
                subtitle: "切换设置页与悬停弹窗的视觉风格。"
            ) {
                PetSegmentControl(
                    options: PetSurfaceTheme.allCases.map { ($0, $0.title) },
                    selection: Binding(
                        get: { model.surfaceTheme },
                        set: { newValue in
                            model.surfaceTheme = newValue
                            model.onSurfaceThemeChange(newValue)
                        }
                    ),
                    isGlass: isGlass
                )
            }

            PetCardDivider(isGlass: isGlass)

            PetSettingsRow(
                "截图堆叠方式",
                subtitle: "展开截图栈时多张截图卡片的排布形态。"
            ) {
                PetSegmentControl(
                    options: ScreenshotStackStyle.allCases.map { ($0, $0.title) },
                    selection: Binding(
                        get: { model.stackStyle },
                        set: { newValue in
                            model.stackStyle = newValue
                            model.onStackStyleChange(newValue)
                        }
                    ),
                    isGlass: isGlass
                )
            }

            PetCardDivider(isGlass: isGlass)

            PetSettingsRow(
                "选择器交互",
                subtitle: "切换延迟时间选择器的弹出方式。"
            ) {
                PetSegmentControl(
                    options: PetPickerStyle.allCases.map { ($0, $0.title) },
                    selection: Binding(
                        get: { model.pickerStyle },
                        set: { newValue in
                            model.pickerStyle = newValue
                            model.onPickerStyleChange(newValue)
                        }
                    ),
                    isGlass: isGlass
                )
            }

            PetCardDivider(isGlass: isGlass)

            PetSettingsRow(
                "截图文件夹",
                subtitle: "所有投喂给桌宠的截图均以原图保存在本地。"
            ) {
                PetActionButton("在访达打开", isGlass: isGlass) {
                    model.onOpenFolder()
                }
            }
        }
    }

    private var updateBanner: some View {
        PetCardSection("发现新版本", isGlass: isGlass) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(updateHeadline)
                            .font(.system(size: 13, weight: .semibold))
                        Text(updateSubtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    updatePrimaryButton
                }
                if case .downloading(_, let progress) = updater.state {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }
            }
        }
    }

    private var updateSection: some View {
        PetCardSection("关于与更新", isGlass: isGlass) {
            VStack(alignment: .leading, spacing: 8) {
                PetSettingsRow(
                    "当前版本 \(updater.currentVersion.displayString)",
                    subtitle: updateSubtitle
                ) {
                    HStack(spacing: 7) {
                        if case .available = updater.state {
                            PetActionButton("发布页", isGlass: isGlass) {
                                updater.openReleasePage()
                            }
                        }
                        updatePrimaryButton
                    }
                }
                if case .downloading(_, let progress) = updater.state {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }
            }
        }
    }

    private var updateHeadline: String {
        switch updater.state {
        case .available(let release):
            return updater.isSimulated ? "发现模拟新版本 \(release.version.displayString)" : "新版本 \(release.version.displayString) 已就绪"
        case .downloading(let release, let progress):
            return "正在下载 \(release.version.displayString) · \(Int((progress * 100).rounded()))%"
        case .readyToRestart(let release, _):
            return "\(release.version.displayString) 下载完成，重启即可更新"
        case .checking:
            return "正在检查更新…"
        case .upToDate:
            return "已是最新版本"
        case .failed(let message):
            return message
        case .idle:
            return "自动检查 GitHub Release"
        }
    }

    private var updateSubtitle: String {
        switch updater.state {
        case .available(let release):
            if updater.canInstallInPlace && release.zipAssetURL != nil {
                return "当前 \(updater.currentVersion.displayString)，可下载并重启自动更新。"
            }
            return "当前 \(updater.currentVersion.displayString)，点击前往 GitHub 发布页下载。"
        case .downloading(_, let progress):
            return "正在后台下载更新包（\(Int((progress * 100).rounded()))%），完成后可重启替换。"
        case .readyToRestart:
            return "更新包已校验通过，点击「重启以更新」会自动替换并重新打开。"
        case .checking:
            return "正在连接 GitHub Releases API…"
        case .upToDate:
            return updater.isSimulated ? "模拟更新流程已走完。" : "当前已经是最新版本。"
        case .failed(let message):
            return message
        case .idle:
            return "启动后自动静默检查，每 12 小时复查一次。"
        }
    }

    @ViewBuilder
    private var updatePrimaryButton: some View {
        switch updater.state {
        case .checking:
            PetActionButton("检查中…", isGlass: isGlass) {}
                .disabled(true)
        case .available(let release):
            if updater.canInstallInPlace && release.zipAssetURL != nil {
                PetActionButton("立即更新", isGlass: isGlass) {
                    updater.downloadUpdate()
                }
            } else {
                PetActionButton("前往下载", isGlass: isGlass) {
                    updater.openReleasePage()
                }
            }
        case .downloading:
            PetActionButton("下载中…", isGlass: isGlass) {}
                .disabled(true)
        case .readyToRestart:
            PetActionButton("重启以更新", isGlass: isGlass) {
                updater.restartToUpdate()
            }
        case .idle, .upToDate, .failed:
            PetActionButton("检查更新", isGlass: isGlass) {
                updater.checkForUpdates(userInitiated: true)
            }
        }
    }
}

struct PetUpdateBubbleView: View {
    @ObservedObject var updater: AppUpdater
    let surfaceTheme: PetSurfaceTheme
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var isGlass: Bool { surfaceTheme == .liquidGlass }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(titleText)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
            }

            if case .downloading(_, let progress) = updater.state {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            } else {
                Text(detailText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 7) {
                Spacer(minLength: 0)
                if case .downloading = updater.state {
                    PetActionButton("后台下载", isGlass: isGlass) {
                        onDismiss()
                    }
                } else {
                    PetActionButton("稍后再说", isGlass: isGlass) {
                        updater.dismissPromptForCurrentRelease()
                        onDismiss()
                    }
                    actionButton
                }
            }
        }
        .padding(12)
        .frame(width: 248)
        .background(bubbleBackdrop)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                    lineWidth: 0.75
                )
        )
    }

    @ViewBuilder
    private var bubbleBackdrop: some View {
        if isGlass {
            PetGlassWindowBackdropView()
        } else {
            colorScheme == .dark ? Color(white: 0.12).opacity(0.96) : Color.white.opacity(0.96)
        }
    }

    private var iconName: String {
        switch updater.state {
        case .readyToRestart: return "arrow.clockwise.circle.fill"
        case .downloading: return "arrow.down.circle"
        default: return "sparkles"
        }
    }

    private var titleText: String {
        switch updater.state {
        case .available(let release):
            return updater.isSimulated ? "模拟更新 \(release.version.displayString)" : "发现新版本 \(release.version.displayString)"
        case .downloading(_, let progress):
            return "正在下载 \(Int((progress * 100).rounded()))%"
        case .readyToRestart(let release, _):
            return "\(release.version.displayString) 已就绪"
        case .failed:
            return "更新失败"
        default:
            return "软件更新"
        }
    }

    private var detailText: String {
        switch updater.state {
        case .available(let release):
            if updater.canInstallInPlace && release.zipAssetURL != nil {
                return "点击立即下载，完成后重启即可自动更新。"
            }
            return "点击前往 GitHub 发布页下载新版本。"
        case .readyToRestart:
            return "更新包已校验，点击「重启以更新」完成替换。"
        case .failed(let message):
            return message
        default:
            return ""
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch updater.state {
        case .available(let release):
            if updater.canInstallInPlace && release.zipAssetURL != nil {
                PetActionButton("立即更新", isGlass: isGlass) {
                    updater.downloadUpdate()
                }
            } else {
                PetActionButton("前往下载", isGlass: isGlass) {
                    updater.openReleasePage()
                    onDismiss()
                }
            }
        case .readyToRestart:
            PetActionButton("重启以更新", isGlass: isGlass) {
                updater.restartToUpdate()
                onDismiss()
            }
        case .failed:
            PetActionButton("重试", isGlass: isGlass) {
                updater.checkForUpdates(userInitiated: true)
            }
        default:
            PetActionButton("关闭", isGlass: isGlass) {
                onDismiss()
            }
        }
    }
}

// MARK: - Avatar Badge

private struct PetAvatarBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let isGlass: Bool

    private static let mascotAvatar: NSImage? = {
        guard let url = Bundle.main.url(forResource: "feeding", withExtension: "png"),
              let atlas = NSImage(contentsOf: url) else { return nil }
        var rect = NSRect(origin: .zero, size: atlas.size)
        guard let pixels = atlas.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let frameWidth = pixels.width / 8
        let frameHeight = pixels.height / ((74 + 7) / 8)
        // Crop upper portrait region of frame 0 for a crisp avatar.
        let cropRect = CGRect(
            x: Int(Double(frameWidth) * 0.14),
            y: Int(Double(frameHeight) * 0.04),
            width: Int(Double(frameWidth) * 0.72),
            height: Int(Double(frameHeight) * 0.62)
        )
        guard let cropped = pixels.cropping(to: cropRect) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: 44, height: 44))
    }()

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isGlass
                        ? (colorScheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.62))
                        : (colorScheme == .dark ? Color(white: 0.14) : Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08),
                            lineWidth: 0.75
                        )
                )

            if let image = Self.mascotAvatar {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(2)
            } else {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 44, height: 44)
    }
}

// MARK: - Shortcut Recorder Pill

private struct ShortcutRecorderPill: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hovering = false

    let title: String
    let isRecording: Bool
    let hasShortcut: Bool
    let isGlass: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isRecording {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.system(size: 12, weight: isRecording || hasShortcut ? .medium : .regular))
                    .monospacedDigit()
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .frame(minWidth: 108)
            .background(backgroundShape)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isRecording ? 1.25 : 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var foregroundColor: Color {
        if isRecording {
            return isGlass ? .primary : (colorScheme == .dark ? Color(white: 0.08) : .white)
        }
        return hasShortcut ? .primary : .secondary
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if isRecording {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    isGlass
                        ? (colorScheme == .dark ? Color.white.opacity(0.22) : Color.white.opacity(0.86))
                        : (colorScheme == .dark ? Color(white: 0.94) : Color(white: 0.12))
                )
        } else {
            let base = colorScheme == .dark ? Color.white.opacity(hovering ? 0.14 : 0.08) : Color.black.opacity(hovering ? 0.08 : 0.04)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(base)
        }
    }

    private var borderColor: Color {
        if isRecording {
            return isGlass
                ? (colorScheme == .dark ? Color.white.opacity(0.55) : Color.black.opacity(0.32))
                : (colorScheme == .dark ? Color.white : Color.black)
        }
        return colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)
    }
}

// MARK: - Unified Picker (Compact 3-Row Magnetic Wheel & Native NSMenu)

private struct WheelOption<Value: Hashable> {
    let value: Value
    let buttonTitle: String
    let displayValue: String
    let unit: String?
    let isMajor: Bool
}

private struct PetUnifiedOptionPicker<Value: Hashable>: View {
    @Environment(\.isEnabled) private var isEnabled

    let options: [WheelOption<Value>]
    @Binding var selection: Value
    let interactionStyle: PetPickerStyle
    let isGlass: Bool
    let wheelWidth: CGFloat

    @ViewState private var isWheelOpen = false
    @ViewState private var menuAnchorView: NSView?

    private var currentTitle: String {
        options.first(where: { $0.value == selection })?.buttonTitle ?? ""
    }

    var body: some View {
        Button {
            guard isEnabled else { return }
            switch interactionStyle {
            case .rulerWheel:
                isWheelOpen.toggle()
            case .nativeMenu:
                presentNativeMenu()
            }
        } label: {
            PetPickerCapsuleLabel(title: currentTitle, isGlass: isGlass, isActive: isWheelOpen)
        }
        .buttonStyle(.plain)
        .background(PetMenuAnchorBridge(anchorView: $menuAnchorView))
        .popover(isPresented: $isWheelOpen, arrowEdge: .bottom) {
            PetVerticalMagneticWheelPopover(
                options: options,
                selection: $selection,
                isGlass: isGlass,
                width: wheelWidth,
                close: { isWheelOpen = false }
            )
        }
        .opacity(isEnabled ? 1 : 0.45)
    }

    private func presentNativeMenu() {
        guard let anchor = menuAnchorView else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        var selectedItem: NSMenuItem?
        for option in options {
            let item = NSMenuItem(title: option.buttonTitle, action: #selector(PetMenuActionTarget.select(_:)), keyEquivalent: "")
            let target = PetMenuActionTarget {
                if selection != option.value {
                    selection = option.value
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            item.target = target
            item.representedObject = target
            item.state = (option.value == selection) ? .on : .off
            if option.value == selection { selectedItem = item }
            menu.addItem(item)
        }
        menu.popUp(positioning: selectedItem, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }
}

private final class PetMenuActionTarget: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func select(_ sender: Any?) { handler() }
}

private struct PetMenuAnchorBridge: NSViewRepresentable {
    @Binding var anchorView: NSView?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { anchorView = view }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if anchorView !== nsView {
            DispatchQueue.main.async { anchorView = nsView }
        }
    }
}

private struct PetMiniDialKnurlIcon: View {
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2.0) {
            Capsule(style: .continuous)
                .frame(width: 5.0, height: 1.15)
            Capsule(style: .continuous)
                .frame(width: 8.0, height: 1.25)
            Capsule(style: .continuous)
                .frame(width: 5.0, height: 1.15)
        }
        .foregroundStyle(highlighted ? Color.primary.opacity(0.82) : Color.secondary.opacity(0.75))
        .frame(width: 9, height: 10, alignment: .trailing)
    }
}

private struct PetPickerCapsuleLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hovering = false

    let title: String
    let isGlass: Bool
    let isActive: Bool

    var body: some View {
        let content = HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 3)
            PetMiniDialKnurlIcon(highlighted: hovering || isActive)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .frame(width: 88, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

        Group {
            if isGlass, #available(macOS 26.0, *) {
                let tint = colorScheme == .dark
                    ? Color.white.opacity(isActive ? 0.16 : (hovering ? 0.10 : 0.04))
                    : Color.white.opacity(isActive ? 0.65 : (hovering ? 0.45 : 0.28))
                content
                    .glassEffect(.regular.tint(tint).interactive(), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.09),
                                lineWidth: 0.75
                            )
                    )
            } else {
                let fill = colorScheme == .dark
                    ? Color.white.opacity(isActive ? 0.16 : (hovering ? 0.12 : 0.07))
                    : Color.black.opacity(isActive ? 0.10 : (hovering ? 0.07 : 0.04))
                let stroke = colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.13)
                content
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(fill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(stroke, lineWidth: 0.75)
                    )
            }
        }
        .onHover { hovering = $0 }
    }
}

private struct PetVerticalMagneticWheelPopover<Value: Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme

    let options: [WheelOption<Value>]
    @Binding var selection: Value
    let isGlass: Bool
    let width: CGFloat
    let close: () -> Void

    @ViewState private var dragStartIndex: Int?
    @ViewState private var dragOffset: CGFloat = 0

    private let rowHeight: CGFloat = 28
    private let drumHeight: CGFloat = 90

    private var selectedIndex: Int {
        options.firstIndex(where: { $0.value == selection }) ?? 0
    }

    private var selectedOption: WheelOption<Value> {
        options[selectedIndex]
    }

    var body: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(lensFill)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(lensStroke, lineWidth: 0.75)
                )
                .frame(height: 30)
                .padding(.horizontal, 7)

            if let unit = selectedOption.unit {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Text(unit)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }
                .padding(.horizontal, 13)
                .allowsHitTesting(false)
            }

            ZStack {
                ForEach(Array(options.enumerated()), id: \.offset) { idx, option in
                    let relativeSteps = CGFloat(idx - selectedIndex) + (dragOffset / rowHeight)
                    let yOffset = relativeSteps * rowHeight
                    let distance = abs(relativeSteps)
                    let isSelected = idx == selectedIndex
                    let visible = distance <= 1.35

                    if visible {
                        wheelRow(option: option, isSelected: isSelected, distance: distance)
                            .frame(height: rowHeight)
                            .offset(y: yOffset)
                            .onTapGesture {
                                if isSelected {
                                    close()
                                } else {
                                    selectIndex(idx)
                                }
                            }
                    }
                }
            }
            .animation(.spring(response: 0.22, dampingFraction: 0.80), value: selectedIndex)
            .frame(height: drumHeight)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.14),
                        .init(color: .black, location: 0.86),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .frame(width: width, height: drumHeight)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    if dragStartIndex == nil {
                        dragStartIndex = selectedIndex
                    }
                    let startIdx = dragStartIndex ?? selectedIndex
                    let stepDelta = Int(round(-value.translation.height / rowHeight))
                    let targetIdx = min(max(0, startIdx + stepDelta), options.count - 1)
                    if targetIdx != selectedIndex {
                        selectIndex(targetIdx)
                    }
                    let remainder = value.translation.height + CGFloat(targetIdx - startIdx) * rowHeight
                    dragOffset = remainder * 0.25
                }
                .onEnded { _ in
                    dragStartIndex = nil
                    withAnimation(.spring(response: 0.20, dampingFraction: 0.82)) {
                        dragOffset = 0
                    }
                }
        )
        .overlay {
            PetVerticalScrollStepCatcher { step in
                let next = min(max(0, selectedIndex + step), options.count - 1)
                selectIndex(next)
            }
        }
        .background {
            if !isGlass {
                (colorScheme == .dark ? Color(white: 0.11) : Color(white: 0.99))
                    .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func wheelRow(option: WheelOption<Value>, isSelected: Bool, distance: CGFloat) -> some View {
        let opacity = isSelected ? 1.0 : max(0.32, 0.72 - Double(max(0, distance - 1.0)) * 0.4)
        let scale: CGFloat = isSelected ? 1.0 : 0.94

        if option.unit != nil {
            let tickW: CGFloat = option.isMajor ? (isSelected ? 11 : 9.5) : (isSelected ? 5.5 : 4.5)
            let tickH: CGFloat = isSelected ? 1.6 : 1.25
            let tickColor: Color = isSelected
                ? (colorScheme == .dark ? Color.white : Color.black)
                : (colorScheme == .dark ? Color.white.opacity(option.isMajor ? 0.55 : 0.32) : Color.black.opacity(option.isMajor ? 0.45 : 0.25))

            HStack(spacing: 0) {
                Capsule(style: .continuous)
                    .fill(tickColor)
                    .frame(width: tickW, height: tickH)
                    .frame(width: 28, alignment: .leading)

                Text(option.displayValue)
                    .font(.system(size: isSelected ? 14 : 12.5, weight: isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .lineLimit(1)

                Color.clear
                    .frame(width: 28, height: 1)
            }
            .padding(.horizontal, 13)
            .scaleEffect(scale)
            .opacity(opacity)
            .contentShape(Rectangle())
        } else {
            let tickW: CGFloat = isSelected ? 7.5 : 4.5
            let tickH: CGFloat = isSelected ? 1.5 : 1.15
            let tickColor: Color = isSelected
                ? (colorScheme == .dark ? Color.white.opacity(0.85) : Color.black.opacity(0.80))
                : (colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.24))

            HStack(spacing: 0) {
                Capsule(style: .continuous)
                    .fill(tickColor)
                    .frame(width: tickW, height: tickH)
                    .frame(width: 14, alignment: .leading)

                Text(option.displayValue)
                    .font(.system(size: isSelected ? 12.5 : 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .lineLimit(1)

                Capsule(style: .continuous)
                    .fill(tickColor)
                    .frame(width: tickW, height: tickH)
                    .frame(width: 14, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .scaleEffect(scale)
            .opacity(opacity)
            .contentShape(Rectangle())
        }
    }

    private var lensFill: Color {
        if isGlass {
            return colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.065)
        }
        return colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.06)
    }

    private var lensStroke: Color {
        if isGlass {
            return colorScheme == .dark ? Color.white.opacity(0.22) : Color.black.opacity(0.08)
        }
        return colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)
    }

    private func selectIndex(_ index: Int) {
        guard index >= 0 && index < options.count else { return }
        let target = options[index].value
        guard target != selection else { return }
        selection = target
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

private struct PetVerticalScrollStepCatcher: NSViewRepresentable {
    let onStep: (Int) -> Void

    func makeNSView(context: Context) -> ScrollStepView {
        let view = ScrollStepView()
        view.onStep = onStep
        return view
    }

    func updateNSView(_ nsView: ScrollStepView, context: Context) {
        nsView.onStep = onStep
    }

    final class ScrollStepView: NSView {
        var onStep: ((Int) -> Void)?
        private var accumulatedY: CGFloat = 0
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                let local = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(local) else { return event }
                guard event.momentumPhase.isEmpty else { return event }
                let dy = event.scrollingDeltaY
                guard abs(dy) > 0.15 else { return event }
                if event.phase == .began || event.phase == .ended || event.phase == .cancelled {
                    self.accumulatedY = 0
                }
                self.accumulatedY += dy
                let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 22 : 1
                if abs(self.accumulatedY) >= threshold {
                    let step = self.accumulatedY < 0 ? 1 : -1
                    self.accumulatedY = 0
                    self.onStep?(step)
                }
                return nil
            }
        }

        private func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}

// MARK: - Cards, Rows & Styled Controls

private struct PetCardSection<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let isGlass: Bool
    let content: () -> Content

    init(_ title: String, isGlass: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.isGlass = isGlass
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(cardBorderColor, lineWidth: 0.75)
            )
        }
    }

    @ViewBuilder
    private var cardBackground: some View {
        if isGlass {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.54))
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color(white: 0.12) : Color.white)
        }
    }

    private var cardBorderColor: Color {
        if isGlass {
            return colorScheme == .dark ? Color.white.opacity(0.18) : Color.white.opacity(0.75)
        }
        return colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.09)
    }
}

private struct PetCardDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    let isGlass: Bool

    var body: some View {
        Rectangle()
            .fill(
                isGlass
                    ? (colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07))
                    : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
            )
            .frame(height: 0.75)
            .padding(.horizontal, 14)
    }
}

private struct PetSettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let dimmed: Bool
    let control: () -> Control

    init(_ title: String, subtitle: String? = nil, dimmed: Bool = false, @ViewBuilder control: @escaping () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.dimmed = dimmed
        self.control = control
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 12) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(dimmed ? .secondary : .primary)
                Spacer(minLength: 8)
                control()
            }
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct PetSegmentControl<Value: Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme
    let options: [(Value, String)]
    @Binding var selection: Value
    let isGlass: Bool

    var body: some View {
        if isGlass {
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { item in
                    let active = selection == item.0
                    Button {
                        if selection != item.0 {
                            selection = item.0
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                    } label: {
                        Text(item.1)
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? .primary : .secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background {
                                if active {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(colorScheme == .dark ? Color.white.opacity(0.22) : Color.white.opacity(0.88))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.30) : Color.white, lineWidth: 0.7)
                                        )
                                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.11), radius: 2.5, y: 1)
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.065))
            )
        } else {
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { item in
                    let active = selection == item.0
                    Button {
                        if selection != item.0 {
                            selection = item.0
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                    } label: {
                        Text(item.1)
                            .font(.system(size: 12, weight: active ? .medium : .regular))
                            .foregroundStyle(active ? (colorScheme == .dark ? Color(white: 0.08) : .white) : .primary.opacity(0.82))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(active ? (colorScheme == .dark ? Color(white: 0.94) : Color(white: 0.12)) : .clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
            )
        }
    }
}

private struct PetToggle: View {
    @Binding var isOn: Bool
    let isGlass: Bool

    var body: some View {
        if isGlass {
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        } else {
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(PetMonochromeSwitchStyle())
        }
    }
}

private struct PetMonochromeSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let trackFill: Color = on
            ? (colorScheme == .dark ? Color(white: 0.94) : Color(white: 0.12))
            : (colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.16))
        let knobFill: Color = on
            ? (colorScheme == .dark ? Color(white: 0.10) : .white)
            : .white

        Button {
            withAnimation(.easeOut(duration: 0.14)) {
                configuration.isOn.toggle()
            }
        } label: {
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(trackFill)
                    .frame(width: 34, height: 19)
                Circle()
                    .fill(knobFill)
                    .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
                    .frame(width: 15, height: 15)
                    .padding(2)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

private struct PetActionButton: View {
    let title: String
    let isGlass: Bool
    let action: () -> Void

    init(_ title: String, isGlass: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isGlass = isGlass
        self.action = action
    }

    var body: some View {
        if isGlass, #available(macOS 26.0, *) {
            Button(title, action: action)
                .buttonStyle(.glass)
                .controlSize(.small)
        } else {
            Button(title, action: action)
                .buttonStyle(PetMonochromeActionButtonStyle())
        }
    }
}

private struct PetMonochromeActionButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @ViewState private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let baseFill = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04)
        let hoverFill = colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
        let pressFill = colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.13)
        let stroke = colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)

        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(configuration.isPressed ? pressFill : (hovering ? hoverFill : baseFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.75)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .onHover { hovering = $0 }
    }
}

struct PetGlassWindowBackdropView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let view = NSGlassEffectView()
            view.style = .regular
            return view
        }
        let visual = NSVisualEffectView()
        visual.material = .hudWindow
        visual.blendingMode = .behindWindow
        visual.state = .active
        return visual
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

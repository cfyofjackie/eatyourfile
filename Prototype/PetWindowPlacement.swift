import AppKit

final class PetWindowPlacement: NSObject, NSWindowDelegate {
    private let preferences: PetPreferences

    init(defaults: UserDefaults = .standard) {
        preferences = PetPreferences(defaults: defaults)
        super.init()
    }

    func restore(_ window: NSWindow) {
        let available = NSScreen.screens.map(\.visibleFrame)
        guard let workArea = NSScreen.main?.visibleFrame ?? available.first else { return }
        let size = window.frame.size
        let fallback = NSPoint(x: workArea.maxX - size.width - 26, y: workArea.minY + 125)
        let desired = preferences.windowOrigin ?? fallback
        window.setFrameOrigin(Self.visibleOrigin(for: desired, windowSize: size, in: available))
    }

    func windowDidMove(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        preferences.saveWindowOrigin(window.frame.origin)
    }

    static func visibleOrigin(for requested: NSPoint, windowSize: NSSize, in workAreas: [NSRect]) -> NSPoint {
        let origins = workAreas.map { area in
            NSPoint(x: max(area.minX, min(requested.x, area.maxX - windowSize.width)),
                    y: max(area.minY, min(requested.y, area.maxY - windowSize.height)))
        }
        return origins.min {
            hypot($0.x - requested.x, $0.y - requested.y) < hypot($1.x - requested.x, $1.y - requested.y)
        } ?? requested
    }
}

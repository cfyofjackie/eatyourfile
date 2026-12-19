import Foundation

struct PetShortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let label: String
}

enum PetSurfaceTheme: String, CaseIterable, Identifiable {
    case monochrome
    case liquidGlass

    var id: String { rawValue }

    var title: String {
        switch self {
        case .monochrome: return "纯黑白"
        case .liquidGlass: return "液态玻璃"
        }
    }
}

enum PetPickerStyle: String, CaseIterable, Identifiable {
    case rulerWheel
    case nativeMenu

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rulerWheel: return "刻度滚轮"
        case .nativeMenu: return "原生下拉"
        }
    }
}

struct PetPreferences {
    static let hoverDelays = [200, 300, 500, 800]

    private static let shortcutKey = "clipboardShortcut"
    private static let delayKey = "retrievalHoverMilliseconds"
    private static let stackStyleKey = "screenshotStackStyle"
    private static let idleKey = "idleAnimationsEnabled"
    private static let positionKey = "petWindowOrigin"
    private static let surfaceThemeKey = "petSurfaceTheme"
    private static let pickerStyleKey = "petPickerInteractionStyle"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var shortcut: PetShortcut? {
        get {
            guard let data = defaults.data(forKey: Self.shortcutKey) else { return nil }
            return try? JSONDecoder().decode(PetShortcut.self, from: data)
        }
        nonmutating set {
            if let newValue {
                defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.shortcutKey)
            } else {
                defaults.removeObject(forKey: Self.shortcutKey)
            }
        }
    }

    var hoverMilliseconds: Int {
        get {
            let stored = defaults.integer(forKey: Self.delayKey)
            return Self.hoverDelays.contains(stored) ? stored : 300
        }
        nonmutating set { defaults.set(newValue, forKey: Self.delayKey) }
    }

    var stackStyleValue: Int {
        get { defaults.integer(forKey: Self.stackStyleKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.stackStyleKey) }
    }

    var idleAnimationsEnabled: Bool {
        get { defaults.object(forKey: Self.idleKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.idleKey) }
    }

    var surfaceTheme: PetSurfaceTheme {
        get {
            let stored = defaults.string(forKey: Self.surfaceThemeKey) ?? ""
            return PetSurfaceTheme(rawValue: stored) ?? .monochrome
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.surfaceThemeKey) }
    }

    var pickerStyle: PetPickerStyle {
        get {
            let stored = defaults.string(forKey: Self.pickerStyleKey) ?? ""
            return PetPickerStyle(rawValue: stored) ?? .rulerWheel
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.pickerStyleKey) }
    }

    var windowOrigin: CGPoint? {
        guard let values = defaults.array(forKey: Self.positionKey) as? [Double],
              values.count == 2, values.allSatisfy(\.isFinite) else { return nil }
        return CGPoint(x: values[0], y: values[1])
    }

    func saveWindowOrigin(_ origin: CGPoint) {
        defaults.set([Double(origin.x), Double(origin.y)], forKey: Self.positionKey)
    }
}

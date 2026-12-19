import Carbon

final class GlobalPasteShortcut {
    private static let signature: OSType = 0x44535054 // DSPT
    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var shortcut: PetShortcut?
    private var identifier: UInt32 = 0
    private var pressed = false
    var onInvoke: (() -> Void)?

    init() {
        var events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            return Unmanaged<GlobalPasteShortcut>.fromOpaque(context).takeUnretainedValue().handle(event)
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        if status != noErr { eventHandler = nil }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    @discardableResult
    func set(_ newShortcut: PetShortcut?) -> Bool {
        if let newShortcut, let shortcut,
           newShortcut.keyCode == shortcut.keyCode, newShortcut.modifiers == shortcut.modifiers {
            self.shortcut = newShortcut
            return true
        }
        var nextHotKey: EventHotKeyRef?
        let nextID = identifier &+ 1
        if let newShortcut {
            guard eventHandler != nil else { return false }
            let status = RegisterEventHotKey(newShortcut.keyCode, newShortcut.modifiers,
                                             EventHotKeyID(signature: Self.signature, id: nextID),
                                             GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &nextHotKey)
            guard status == noErr else { return false }
        }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nextHotKey
        identifier = nextID
        shortcut = newShortcut
        pressed = false
        return true
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard status == noErr, hotKey != nil,
              id.signature == Self.signature, id.id == identifier else { return OSStatus(eventNotHandledErr) }
        if GetEventKind(event) == UInt32(kEventHotKeyPressed) {
            pressed = true
        } else if pressed {
            pressed = false
            onInvoke?()
        }
        return noErr
    }
}

import Cocoa
import Carbon

/// Global keyboard shortcut manager using Carbon Events API
class KeyboardShortcutManager {
    private var eventHotKeyRef: EventHotKeyRef?
    private var onToggle: (() -> Void)?

    static let shared = KeyboardShortcutManager()

    /// Human-readable shortcut description
    static let shortcutLabel = "⌃⌥D"

    private init() {}

    /// Register global hotkey: Control+Option+D ("D" for Display)
    func register(onToggle: @escaping () -> Void) {
        self.onToggle = onToggle

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerRef = UnsafeMutablePointer<EventHandlerRef?>.allocate(capacity: 1)
        defer { handlerRef.deallocate() }

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData = userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<KeyboardShortcutManager>.fromOpaque(userData).takeUnretainedValue()
                manager.onToggle?()
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            handlerRef
        )

        // Register hotkey: Control+Option+D
        // Key code for 'D' is kVK_ANSI_D = 2
        let hotKeyID = EventHotKeyID(signature: fourCharCode("CMon"), id: 1)
        let modifiers: UInt32 = UInt32(controlKey | optionKey)

        RegisterEventHotKey(
            UInt32(kVK_ANSI_D),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &eventHotKeyRef
        )
    }

    func unregister() {
        if let ref = eventHotKeyRef {
            UnregisterEventHotKey(ref)
            eventHotKeyRef = nil
        }
    }

    deinit {
        unregister()
    }
}

private func fourCharCode(_ string: String) -> OSType {
    var result: OSType = 0
    for char in string.utf8.prefix(4) {
        result = result << 8 + OSType(char)
    }
    return result
}

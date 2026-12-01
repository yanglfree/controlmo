import Carbon
import ControlMoCore
import Foundation

/// Global hotkey (⌃⌥D) via Carbon.
///
/// Deliberately not `@MainActor`: the Carbon callback is a C function pointer and
/// hops to the main queue itself, which keeps the isolation checking simple.
final class HotkeyManager {
    static let shared = HotkeyManager()
    static let shortcutLabel = "⌃⌥D"

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var action: (() -> Void)?
    private let signature: OSType = 0x434D_6F31 // "CMo1"

    private init() {}

    @discardableResult
    func register(_ action: @escaping () -> Void) -> Bool {
        unregister()
        self.action = action

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { manager.action?() }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )

        guard handlerStatus == noErr else {
            Log.app.error("InstallEventHandler failed: \(handlerStatus)")
            return false
        }

        let hotKeyID = EventHotKeyID(signature: signature, id: 1)
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_D),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        guard registerStatus == noErr else {
            Log.app.error("RegisterEventHotKey failed: \(registerStatus) (shortcut already taken?)")
            unregister()
            return false
        }
        Log.app.notice("Global hotkey registered")
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        action = nil
    }

    deinit {
        unregister()
    }
}

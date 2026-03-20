import Foundation
import IOKit
import CoreGraphics
import AppKit

/// Display off modes
enum DisplayOffMode: String {
    case instant = "instant"     // Black overlay (instant on/off, backlight stays on)
    case deepSleep = "deepSleep" // DPMS sleep (real off, 3-5s wake delay)
}

/// Represents an external display
struct ExternalDisplay: Identifiable {
    let id: CGDirectDisplayID
    let name: String

    var displayDescription: String {
        return "\(name) (ID: \(id))"
    }
}

/// Manages display discovery and controls display power
class DisplayManager: ObservableObject {
    @Published var displays: [ExternalDisplay] = []
    @Published var lastError: String?
    @Published var isDisplayOff: Bool = false
    @Published var currentMode: DisplayOffMode = .instant

    let sleepController = DisplaySleepController()
    let overlayController = BlackOverlayController()
    private var displayWakeObserver: NSObjectProtocol?

    init() {
        // Listen for display wake notifications
        displayWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleDisplayWake()
        }

        // When overlay is dismissed by user (click/keypress), sync state
        overlayController.onDismissed = { [weak self] in
            self?.isDisplayOff = false
        }
    }

    deinit {
        if let observer = displayWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    // MARK: - Display Discovery

    func refreshDisplays() {
        var foundDisplays: [ExternalDisplay] = []

        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        let result = CGGetOnlineDisplayList(16, &displayIDs, &displayCount)

        guard result == .success else {
            DispatchQueue.main.async { self.lastError = "无法获取显示器列表" }
            return
        }

        for i in 0 ..< Int(displayCount) {
            let displayID = displayIDs[i]
            if CGDisplayIsBuiltin(displayID) != 0 { continue }
            let name = getDisplayName(displayID: displayID)
            foundDisplays.append(ExternalDisplay(id: displayID, name: name))
        }

        DispatchQueue.main.async {
            self.displays = foundDisplays
            self.lastError = foundDisplays.isEmpty ? "未检测到外接显示器" : nil
        }
    }

    // MARK: - Display Control

    func turnOffDisplays() {
        switch currentMode {
        case .instant:
            // Black overlay - instant, runs on main thread
            DispatchQueue.main.async {
                self.overlayController.showOverlay()
                self.isDisplayOff = true
            }

        case .deepSleep:
            // DPMS sleep - real off, async
            DispatchQueue.global(qos: .userInitiated).async {
                let success = self.sleepController.sleepDisplays()
                DispatchQueue.main.async {
                    if success {
                        self.isDisplayOff = true
                    } else {
                        self.lastError = "无法关闭显示器"
                    }
                }
            }
        }
    }

    func wakeDisplays() {
        switch currentMode {
        case .instant:
            DispatchQueue.main.async {
                self.overlayController.hideOverlay()
                self.isDisplayOff = false
            }

        case .deepSleep:
            _ = sleepController.wakeDisplays()
            DispatchQueue.main.async {
                self.isDisplayOff = false
            }
        }
    }

    func toggleDisplays() {
        if isDisplayOff {
            wakeDisplays()
        } else {
            turnOffDisplays()
        }
    }

    func switchMode(_ mode: DisplayOffMode) {
        // If display is off, wake first with current mode, then switch
        if isDisplayOff {
            wakeDisplays()
        }
        currentMode = mode
    }

    // MARK: - Private

    private func handleDisplayWake() {
        if isDisplayOff && currentMode == .deepSleep {
            sleepController.markAsAwake()
            isDisplayOff = false
        }
    }

    private func getDisplayName(displayID: CGDirectDisplayID) -> String {
        if let dictionary = CoreDisplay_DisplayCreateInfoDictionary(displayID)?.takeRetainedValue() as NSDictionary?,
           let nameDict = dictionary["DisplayProductName"] as? [String: String],
           let name = nameDict["en_US"] ?? nameDict["zh_CN"] ?? nameDict.first?.value {
            return name
        }
        return "外接显示器 \(displayID)"
    }
}

import Foundation
import IOKit
import IOKit.pwr_mgt
import CoreGraphics

// MARK: - IOAVService Type Alias
typealias IOAVService = CFTypeRef

// MARK: - Private API Declarations

@_silgen_name("IOAVServiceCreateWithService")
func IOAVServiceCreateWithService(
    _ allocator: CFAllocator?,
    _ service: io_service_t
) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOAVServiceWriteI2C")
func IOAVServiceWriteI2C(
    _ service: IOAVService,
    _ chipAddress: UInt32,
    _ dataAddress: UInt32,
    _ inputBuffer: UnsafeMutableRawPointer,
    _ inputBufferSize: UInt32
) -> IOReturn

@_silgen_name("IOAVServiceReadI2C")
func IOAVServiceReadI2C(
    _ service: IOAVService,
    _ chipAddress: UInt32,
    _ offset: UInt32,
    _ outputBuffer: UnsafeMutableRawPointer,
    _ outputBufferSize: UInt32
) -> IOReturn

@_silgen_name("CoreDisplay_DisplayCreateInfoDictionary")
func CoreDisplay_DisplayCreateInfoDictionary(
    _ displayID: CGDirectDisplayID
) -> Unmanaged<CFDictionary>?

// MARK: - IOPMAssertionDeclareUserActivity (private but stable API)

@_silgen_name("IOPMAssertionDeclareUserActivity")
func IOPMAssertionDeclareUserActivity(
    _ name: CFString,
    _ userType: UInt32,
    _ assertionID: UnsafeMutablePointer<IOPMAssertionID>
) -> IOReturn

let kIOPMUserActiveLocal: UInt32 = 0

// MARK: - Display Sleep Controller

/// Controls display sleep using pmset + IOPMAssertion
/// with fast wake via IOPMAssertionDeclareUserActivity
class DisplaySleepController {
    private var sleepAssertionID: IOPMAssertionID = 0
    private(set) var isDisplayAsleep = false

    /// Put all displays to sleep while preventing Mac from sleeping
    func sleepDisplays() -> Bool {
        guard !isDisplayAsleep else {
            print("[Sleep] Displays already asleep")
            return true
        }

        // Step 1: Create assertion to keep Mac awake (critical for clamshell mode!)
        let assertResult = createSleepPreventionAssertion()
        guard assertResult else {
            print("[Sleep] ❌ Cannot prevent system sleep, aborting")
            return false
        }

        // Step 2: Put displays to sleep using pmset
        let pmsetSuccess = runPmsetDisplaySleep()

        if pmsetSuccess {
            isDisplayAsleep = true
            print("[Sleep] ✅ Display sleep triggered via pmset")
            return true
        }

        // Fallback to IODisplayWrangler
        print("[Sleep] pmset failed, trying IODisplayWrangler...")
        let wranglerSuccess = tryIODisplayWrangler(sleep: true)
        if wranglerSuccess {
            isDisplayAsleep = true
            print("[Sleep] ✅ Display sleep triggered via IODisplayWrangler")
            return true
        }

        print("[Sleep] ❌ All methods failed")
        releaseSleepAssertion()
        return false
    }

    /// Wake displays - uses multiple aggressive wake methods for speed
    func wakeDisplays() -> Bool {
        guard isDisplayAsleep else { return true }

        isDisplayAsleep = false

        // 1. Release sleep prevention assertion FIRST (unblocks normal wake)
        releaseSleepAssertion()

        // 2. Declare user activity - this is the fastest way to wake displays
        declareUserActivity()

        // 3. Wake via IODisplayWrangler
        _ = tryIODisplayWrangler(sleep: false)

        // 4. Simulate mouse movement to trigger HID wake
        simulateWakeInput()

        print("[Wake] ✅ All wake signals sent")
        return true
    }

    /// Toggle display sleep state
    func toggleSleep() -> Bool {
        if isDisplayAsleep {
            return wakeDisplays()
        } else {
            return sleepDisplays()
        }
    }

    /// Mark as awake (called from system notification)
    func markAsAwake() {
        if isDisplayAsleep {
            isDisplayAsleep = false
            releaseSleepAssertion()
            print("[Wake] Marked as awake")
        }
    }

    // MARK: - pmset

    private func runPmsetDisplaySleep() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let success = process.terminationStatus == 0
            print("[Sleep] pmset: \(success ? "✅" : "❌") (exit: \(process.terminationStatus))")
            return success
        } catch {
            print("[Sleep] pmset error: \(error)")
            return false
        }
    }

    // MARK: - IODisplayWrangler

    private func tryIODisplayWrangler(sleep: Bool) -> Bool {
        let wranglerService = IOServiceGetMatchingService(0, IOServiceMatching("IODisplayWrangler"))
        guard wranglerService != MACH_PORT_NULL else {
            print("[Wrangler] ❌ Not found")
            return false
        }
        defer { IOObjectRelease(wranglerService) }

        let result = IORegistryEntrySetCFProperty(
            wranglerService,
            "IORequestIdle" as CFString,
            sleep ? kCFBooleanTrue : kCFBooleanFalse
        )
        print("[Wrangler] IORequestIdle=\(sleep): \(result == kIOReturnSuccess ? "✅" : "❌")")
        return result == kIOReturnSuccess
    }

    // MARK: - Wake Methods

    /// Use IOPMAssertionDeclareUserActivity to instantly signal user presence
    /// This is the fastest way to wake the display
    private func declareUserActivity() {
        var activityID: IOPMAssertionID = 0
        let result = IOPMAssertionDeclareUserActivity(
            "ControlMo - User requested display wake" as CFString,
            kIOPMUserActiveLocal,
            &activityID
        )
        print("[Wake] DeclareUserActivity: \(result == kIOReturnSuccess ? "✅" : "❌ 0x\(String(format: "%08X", result))")")
    }

    /// Simulate mouse movement to trigger HID-based display wake
    private func simulateWakeInput() {
        // Get current mouse position
        let currentPos = CGEvent(source: nil)?.location ?? CGPoint(x: 100, y: 100)

        // Move mouse slightly (1px) and back
        if let move1 = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                mouseCursorPosition: CGPoint(x: currentPos.x + 1, y: currentPos.y),
                                mouseButton: .left) {
            move1.post(tap: .cghidEventTap)
        }

        usleep(10000) // 10ms

        if let move2 = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                mouseCursorPosition: currentPos,
                                mouseButton: .left) {
            move2.post(tap: .cghidEventTap)
        }

        print("[Wake] Mouse wake event sent")
    }

    // MARK: - Assertion Management

    private func createSleepPreventionAssertion() -> Bool {
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "ControlMo - Display off, system awake" as CFString,
            &sleepAssertionID
        )

        if result == kIOReturnSuccess {
            print("[Assert] ✅ Created (ID: \(sleepAssertionID))")
            return true
        } else {
            print("[Assert] ❌ Failed: 0x\(String(format: "%08X", result))")
            return false
        }
    }

    private func releaseSleepAssertion() {
        if sleepAssertionID != 0 {
            IOPMAssertionRelease(sleepAssertionID)
            print("[Assert] Released \(sleepAssertionID)")
            sleepAssertionID = 0
        }
    }

    deinit {
        if isDisplayAsleep {
            _ = wakeDisplays()
        }
    }
}

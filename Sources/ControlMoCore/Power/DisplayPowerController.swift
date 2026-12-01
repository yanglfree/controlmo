import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// Owns the power assertions and the `pmset`/wake plumbing.
///
/// Runs as an actor so the blocking `pmset` process and the assertion bookkeeping
/// can never race with a wake triggered from a notification on the main thread.
public actor DisplayPowerController {
    private var assertionID: IOPMAssertionID = 0
    public private(set) var isSleeping = false

    public init() {}

    /// Puts every display to sleep while keeping the Mac awake.
    ///
    /// The assertion is essential in clamshell mode: without it macOS would fall
    /// asleep as soon as the displays do, taking the external output with it.
    @discardableResult
    public func sleepDisplays() -> Bool {
        guard !isSleeping else { return true }

        guard holdAssertion() else {
            Log.power.error("Could not create the sleep-prevention assertion")
            return false
        }

        let ok = ProcessRunner.run("/usr/bin/pmset", ["displaysleepnow"])
        if ok {
            isSleeping = true
            Log.power.notice("Displays asleep (assertion held)")
        } else {
            releaseAssertion()
            Log.power.error("pmset displaysleepnow failed")
        }
        return ok
    }

    /// Wakes displays and releases the assertion.
    public func wakeDisplays() {
        releaseAssertion()
        isSleeping = false

        // Private but stable: the fastest way to declare user presence.
        if let declare = PrivateAPI.declareUserActivity {
            var activityID: IOPMAssertionID = 0
            let result = declare(
                "ControlMo - display wake" as CFString,
                PrivateAPI.userActiveLocal,
                &activityID
            )
            if result != kIOReturnSuccess {
                Log.power.error("IOPMAssertionDeclareUserActivity failed: \(result)")
            }
        }

        // Public fallback that needs no accessibility permission.
        ProcessRunner.run("/usr/bin/caffeinate", ["-u", "-t", "1"])
        Log.power.notice("Wake signals sent")
    }

    @discardableResult
    public func holdAssertion() -> Bool {
        guard assertionID == 0 else { return true }

        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "ControlMo - display off, system awake" as CFString,
            &assertionID
        )
        guard result == kIOReturnSuccess else {
            assertionID = 0
            Log.power.error("IOPMAssertionCreateWithName failed: \(result)")
            return false
        }
        Log.power.debug("Assertion \(self.assertionID) held")
        return true
    }

    public func releaseAssertion() {
        guard assertionID != 0 else { return }
        IOPMAssertionRelease(assertionID)
        Log.power.debug("Assertion \(self.assertionID) released")
        assertionID = 0
    }
}

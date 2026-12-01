import XCTest
@testable import ControlMoCore

final class DisplayStateMachineTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    private func machine(
        _ mode: DisplayOffMode,
        grace: TimeInterval = 3
    ) -> DisplayStateMachine {
        DisplayStateMachine(mode: mode, gracePeriod: grace, maximumReSleepAttempts: 2, now: t0)
    }

    func testInstantModeTogglesOverlay() {
        var machine = machine(.instant)
        XCTAssertEqual(machine.handle(.toggle, now: t0), [.startOverlay])
        XCTAssertEqual(machine.state, .turningOff)
        XCTAssertEqual(machine.handle(.turnOffCompleted, now: t0), [])
        XCTAssertEqual(machine.state, .overlayOff)
        XCTAssertEqual(machine.handle(.toggle, now: t0), [.stopOverlay])
        XCTAssertEqual(machine.state, .on)
    }

    func testDismissOnlyAppliesToOverlay() {
        var machine = machine(.instant)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)
        XCTAssertEqual(machine.handle(.dismiss, now: t0), [.stopOverlay])
        XCTAssertEqual(machine.state, .on)

        // Dismissing while already on must be a no-op.
        XCTAssertEqual(machine.handle(.dismiss, now: t0), [])
    }

    func testWakeCycleForDeepSleep() {
        var machine = machine(.deepSleep)
        _ = machine.handle(.toggle, now: t0)
        XCTAssertEqual(machine.state, .turningOff)
        _ = machine.handle(.turnOffCompleted, now: t0.addingTimeInterval(0.5))
        XCTAssertEqual(machine.state, .deepSleep)

        XCTAssertEqual(machine.handle(.toggle, now: t0.addingTimeInterval(1)), [.stopDeepSleep])
        XCTAssertEqual(machine.state, .waking)

        XCTAssertEqual(machine.handle(.wakeCompleted, now: t0.addingTimeInterval(4)), [.releaseAssertions])
        XCTAssertEqual(machine.state, .on)
        XCTAssertNil(machine.lastOffAt)
    }

    func testUserWakeEndsDeepSleepWithoutRefighting() {
        var machine = machine(.deepSleep)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)

        // A key press arrives well inside the grace period: honour it.
        let effects = machine.handle(
            .screensDidWake(isUserInput: true),
            now: t0.addingTimeInterval(1)
        )
        XCTAssertEqual(effects, [.releaseAssertions])
        XCTAssertEqual(machine.state, .on)
    }

    func testSpuriousWakeTriggersBoundedReSleep() {
        var machine = machine(.deepSleep, grace: 10)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)

        XCTAssertEqual(
            machine.handle(.screensDidWake(isUserInput: false), now: t0.addingTimeInterval(1)),
            [.resleepDeepSleep]
        )
        XCTAssertEqual(machine.state, .deepSleep)
        XCTAssertEqual(machine.reSleepAttempts, 1)

        XCTAssertEqual(
            machine.handle(.screensDidWake(isUserInput: false), now: t0.addingTimeInterval(2)),
            [.resleepDeepSleep]
        )
        XCTAssertEqual(machine.reSleepAttempts, 2)

        // Third strike: give up and stay consistent with the hardware.
        XCTAssertEqual(
            machine.handle(.screensDidWake(isUserInput: false), now: t0.addingTimeInterval(3)),
            [.releaseAssertions]
        )
        XCTAssertEqual(machine.state, .on)
    }

    func testWakeAfterGraceIsAlwaysUserWins() {
        var machine = machine(.deepSleep, grace: 2)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)

        let effects = machine.handle(
            .screensDidWake(isUserInput: false),
            now: t0.addingTimeInterval(5)
        )
        XCTAssertEqual(effects, [.releaseAssertions])
        XCTAssertEqual(machine.state, .on)
    }

    func testOverlaySurvivesSystemWake() {
        var machine = machine(.instant)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)

        XCTAssertEqual(machine.handle(.screensDidWake(isUserInput: true), now: t0), [])
        XCTAssertEqual(machine.state, .overlayOff)
    }

    func testSystemSleepDropsOverlay() {
        var machine = machine(.instant)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)

        XCTAssertEqual(machine.handle(.screensDidSleep, now: t0), [.stopOverlay])
        XCTAssertEqual(machine.state, .on)
    }

    func testDDCModePowerCycle() {
        var machine = machine(.ddc)
        XCTAssertEqual(machine.handle(.toggle, now: t0), [.startDDCPowerOff])
        _ = machine.handle(.turnOffCompleted, now: t0)
        XCTAssertEqual(machine.state, .ddcOff)

        // System wake events must not disturb DDC-off displays.
        XCTAssertEqual(machine.handle(.screensDidWake(isUserInput: true), now: t0), [])
        XCTAssertEqual(machine.state, .ddcOff)

        XCTAssertEqual(machine.handle(.toggle, now: t0), [.stopDDCPowerOff])
        XCTAssertEqual(machine.state, .waking)
        _ = machine.handle(.wakeCompleted, now: t0)
        XCTAssertEqual(machine.state, .on)
    }

    func testFailureRestoresOnState() {
        var machine = machine(.deepSleep)
        _ = machine.handle(.toggle, now: t0)
        XCTAssertEqual(machine.handle(.turnOffFailed, now: t0), [])
        XCTAssertEqual(machine.state, .on)
    }

    func testToggleIgnoredWhileTransitioning() {
        var machine = machine(.instant)
        _ = machine.handle(.toggle, now: t0)
        XCTAssertEqual(machine.handle(.toggle, now: t0), [])
        XCTAssertEqual(machine.state, .turningOff)
    }

    func testLateCompletionAfterDismissIsIgnored() {
        var machine = machine(.instant)
        _ = machine.handle(.toggle, now: t0)
        _ = machine.handle(.turnOffCompleted, now: t0)
        _ = machine.handle(.dismiss, now: t0)
        XCTAssertEqual(machine.state, .on)

        // A stale completion must not flip an awake machine back to "off".
        XCTAssertEqual(machine.handle(.turnOffCompleted, now: t0), [])
        XCTAssertEqual(machine.state, .on)
    }
}

final class DisplayStateMachineModeChangeTests: XCTestCase {
    func testCompletionUsesModeCapturedAtTransitionStart() {
        var machine = DisplayStateMachine(mode: .instant, now: Date(timeIntervalSince1970: 0))
        _ = machine.handle(.toggle, now: Date(timeIntervalSince1970: 0))

        // The user flips the mode picker while the overlay is still coming up.
        machine.mode = .deepSleep
        _ = machine.handle(.turnOffCompleted, now: Date(timeIntervalSince1970: 0))

        XCTAssertEqual(machine.state, .overlayOff, "completion must follow the mode that actually ran")
    }
}

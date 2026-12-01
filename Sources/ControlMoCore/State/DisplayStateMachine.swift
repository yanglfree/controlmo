import Foundation

/// The only source of truth for "are the displays on?".
///
/// Previous versions tracked this in three places (`DisplayManager.isDisplayOff`,
/// `DisplaySleepController.isDisplayAsleep`, `BlackOverlayController.isActive`)
/// and synchronised them by hand, which produced races where the UI disagreed
/// with the hardware. The machine below is a pure value type: it takes an event
/// and returns the effects the coordinator should perform, so every transition
/// can be unit tested without touching real displays.
public enum DisplayPowerState: Equatable, Sendable {
    case on
    case turningOff
    case overlayOff
    case deepSleep
    case ddcOff
    case waking
}

public enum DisplayEvent: Equatable, Sendable {
    case toggle
    /// User clicked the overlay or pressed a key while it was armed.
    case dismiss
    case turnOffCompleted
    case turnOffFailed
    case wakeCompleted
    case screensDidWake(isUserInput: Bool)
    case screensDidSleep
}

public enum DisplayEffect: Equatable, Sendable {
    case startOverlay
    case stopOverlay
    case startDeepSleep
    case stopDeepSleep
    case resleepDeepSleep
    case releaseAssertions
    case startDDCPowerOff
    case stopDDCPowerOff
}

public struct DisplayStateMachine: Sendable {
    public private(set) var state: DisplayPowerState = .on
    /// The mode captured when the machine entered `.turningOff`. Changing the
    /// user's mode while a transition is in flight must not retroactively change
    /// which effect the completion belongs to.
    public private(set) var activeMode: DisplayOffMode
    public private(set) var lastOffAt: Date?
    public private(set) var reSleepAttempts = 0
    public private(set) var lastTransition: Date

    public var mode: DisplayOffMode
    public let gracePeriod: TimeInterval
    public let maximumReSleepAttempts: Int

    public init(
        mode: DisplayOffMode = .instant,
        gracePeriod: TimeInterval = 3.0,
        maximumReSleepAttempts: Int = 2,
        now: Date = Date()
    ) {
        self.mode = mode
        self.activeMode = mode
        self.gracePeriod = gracePeriod
        self.maximumReSleepAttempts = maximumReSleepAttempts
        self.lastTransition = now
    }

    public mutating func handle(_ event: DisplayEvent, now: Date = Date()) -> [DisplayEffect] {
        let effects = transition(event, now: now)
        if !effects.isEmpty {
            lastTransition = now
        }
        return effects
    }

    private mutating func transition(_ event: DisplayEvent, now: Date) -> [DisplayEffect] {
        switch event {
        case .toggle:
            return toggle(now: now)

        case .dismiss:
            guard state == .overlayOff else { return [] }
            state = .on
            return [.stopOverlay]

        case .turnOffCompleted:
            guard state == .turningOff else { return [] }
            reSleepAttempts = 0
            switch activeMode {
            case .instant:
                state = .overlayOff
            case .deepSleep:
                state = .deepSleep
                lastOffAt = now
            case .ddc:
                state = .ddcOff
                lastOffAt = now
            }
            return []

        case .turnOffFailed:
            guard state == .turningOff else { return [] }
            state = .on
            lastOffAt = nil
            return []

        case .wakeCompleted:
            guard state == .waking else { return [] }
            state = .on
            lastOffAt = nil
            reSleepAttempts = 0
            return [.releaseAssertions]

        case let .screensDidWake(isUserInput):
            return handleScreensDidWake(isUserInput: isUserInput, now: now)

        case .screensDidSleep:
            // The system put the displays to sleep on its own (idle, hot corner,
            // Ctrl-Shift-Power). Drop the overlay so it never covers the lock
            // screen, and let the system own the state from here.
            guard state == .overlayOff else { return [] }
            state = .on
            return [.stopOverlay]
        }
    }

    private mutating func toggle(now: Date) -> [DisplayEffect] {
        switch state {
        case .on:
            state = .turningOff
            activeMode = mode
            switch mode {
            case .instant: return [.startOverlay]
            case .deepSleep: return [.startDeepSleep]
            case .ddc: return [.startDDCPowerOff]
            }
        case .overlayOff:
            state = .on
            return [.stopOverlay]
        case .deepSleep:
            state = .waking
            return [.stopDeepSleep]
        case .ddcOff:
            state = .waking
            return [.stopDDCPowerOff]
        case .turningOff, .waking:
            return []
        }
    }

    private mutating func handleScreensDidWake(isUserInput: Bool, now: Date) -> [DisplayEffect] {
        switch state {
        case .deepSleep:
            if isUserInput || !isWithinGrace(now) {
                state = .on
                lastOffAt = nil
                reSleepAttempts = 0
                return [.releaseAssertions]
            }
            if reSleepAttempts < maximumReSleepAttempts {
                reSleepAttempts += 1
                return [.resleepDeepSleep]
            }
            // Give up fighting the system rather than leaving a wrong state.
            state = .on
            lastOffAt = nil
            return [.releaseAssertions]

        case .overlayOff, .ddcOff, .on, .turningOff, .waking:
            // The overlay keeps covering the screen; DDC-off displays are not
            // affected by system wake events at all.
            return []
        }
    }

    private func isWithinGrace(_ now: Date) -> Bool {
        guard let lastOffAt else { return false }
        return now.timeIntervalSince(lastOffAt) < gracePeriod
    }
}

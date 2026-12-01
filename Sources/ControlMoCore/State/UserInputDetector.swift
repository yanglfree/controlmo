import CoreGraphics
import Foundation

/// Detects whether a display wake was caused by the user or by the system.
///
/// This is what lets the app stop guessing with a fixed "grace period": a wake
/// that follows a key press or a click is the user's intent and must never be
/// fought with a re-sleep, while a spurious wake (no input at all) can be.
public enum UserInputDetector {
    /// Seconds since the most recent keyboard/mouse activity.
    public static func secondsSinceLastInput() -> TimeInterval {
        let types: [CGEventType] = [
            .keyDown,
            .flagsChanged,
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .scrollWheel,
        ]
        return types
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .min() ?? .greatestFiniteMagnitude
    }

    public static func isRecentUserInput(within interval: TimeInterval = 0.9) -> Bool {
        secondsSinceLastInput() < interval
    }
}

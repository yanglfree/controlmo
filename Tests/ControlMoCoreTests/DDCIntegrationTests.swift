import XCTest
@testable import ControlMoCore

/// Hardware tests. They are skipped unless `CONTROLMO_DDC_TEST=1` is set, so a
/// normal `swift test` stays hermetic and never touches a real monitor.
final class DDCIntegrationTests: XCTestCase {
    func testExternalDisplayAnswersAndAcceptsWrite() async throws {
        guard ProcessInfo.processInfo.environment["CONTROLMO_DDC_TEST"] == "1" else {
            throw XCTSkip("Set CONTROLMO_DDC_TEST=1 to run hardware DDC tests")
        }

        let displays = DisplayDiscovery.externalDisplays()
        try XCTSkipIf(displays.isEmpty, "No external display connected")

        let service = DDCService()
        let matched = await service.connect(displays: displays)
        try XCTSkipIf(matched.isEmpty, "No DDC channel could be matched")

        let display = displays[0]
        let snapshot = await service.probe(display)
        XCTAssertTrue(snapshot.isAvailable, "DDC probe returned no controls")

        guard let brightness = snapshot.luminance else {
            throw XCTSkip("Display does not report luminance")
        }

        // Writing the current value back proves the write path without changing
        // anything the user can see.
        let written = await service.write(.luminance, value: brightness.current, for: display)
        XCTAssertTrue(written, "DDC luminance write failed")

        // Same for the power control (VCP 0xD6): writing "on" back to a display
        // that already reports "on" is a no-op on the hardware, but exercises the
        // code path the per-display power button uses.
        if let power = snapshot.power, power.current == PowerMode.on.rawValue {
            let powered = await service.write(.powerMode, value: PowerMode.on.rawValue, for: display)
            XCTAssertTrue(powered, "DDC power write failed")
        }
    }
}

import XCTest
@testable import ControlMoCore

final class DDCPacketTests: XCTestCase {
    func testGetRequestForLuminance() {
        // 0x6E ^ 0x82 ^ 0x01 ^ 0x10 = 0xFD
        XCTAssertEqual(DDCPacket.getRequest(vcp: 0x10), [0x82, 0x01, 0x10, 0xFD])
    }

    func testSetRequestForLuminance() {
        // 0x6E ^ 0x84 ^ 0x03 ^ 0x10 ^ 0x00 ^ 0x4B = 0xB2
        XCTAssertEqual(
            DDCPacket.setRequest(vcp: 0x10, value: 75),
            [0x84, 0x03, 0x10, 0x00, 0x4B, 0xB2]
        )
    }

    func testSetRequestEncodesBigEndianValue() {
        let packet = DDCPacket.setRequest(vcp: 0x62, value: 0x1234)
        XCTAssertEqual(Array(packet[3 ... 4]), [0x12, 0x34])
    }

    func testParseValidReply() {
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x5A, 0x9A]
        XCTAssertEqual(DDCPacket.parseReply(reply), VCPValue(current: 90, maximum: 100))
    }

    func testParseRejectsBadChecksum() {
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x5A, 0x00]
        XCTAssertNil(DDCPacket.parseReply(reply))
    }

    func testParseRejectsWrongOpcode() {
        var reply = DDCPacket.getRequest(vcp: 0x10) + [UInt8](repeating: 0, count: 7)
        reply[2] = 0x03
        reply[10] = DDCPacket.checksum(seed: 0x50, bytes: reply, count: 10)
        XCTAssertNil(DDCPacket.parseReply(reply))
    }

    func testParseRejectsShortReply() {
        XCTAssertNil(DDCPacket.parseReply([0x6E, 0x88, 0x02]))
    }

    func testAllVCPCodesAreUnique() {
        let codes = VCP.allCases.map(\.rawValue)
        XCTAssertEqual(Set(codes).count, codes.count)
    }
}

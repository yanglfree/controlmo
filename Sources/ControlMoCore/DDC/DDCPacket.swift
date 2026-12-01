import Foundation

/// DDC/CI wire format for Apple Silicon.
///
/// The packet layout mirrors the implementation used by MonitorControl and m1ddc,
/// which is verified against real hardware:
///
///   Get VCP: 0x82 0x01 <vcp> <checksum>
///   Set VCP: 0x84 0x03 <vcp> <valueHi> <valueLo> <checksum>
///
/// The checksum is a running XOR seeded with `0x6E` (the 7-bit chip address
/// shifted left by one) for requests, and `0x50` for replies.
public enum DDCPacket {
    public static let chipAddress: UInt32 = 0x37
    public static let dataAddress: UInt32 = 0x51
    public static let replyLength = 11

    static let requestSeed: UInt8 = 0x6E // 0x37 << 1
    static let replySeed: UInt8 = 0x50
    static let getOpcode: UInt8 = 0x01
    static let setOpcode: UInt8 = 0x03
    static let replyOpcode: UInt8 = 0x02

    public static func checksum(seed: UInt8, bytes: [UInt8], count: Int) -> UInt8 {
        var value = seed
        for index in 0 ..< min(count, bytes.count) {
            value ^= bytes[index]
        }
        return value
    }

    /// Builds a "Get VCP Feature" request for `vcp`.
    public static func getRequest(vcp: UInt8) -> [UInt8] {
        var packet: [UInt8] = [
            0x80 | 2, // 0x82: request, two bytes follow
            1,        // data length (kept equal to the opcode, as on the wire)
            vcp,
            0,        // checksum placeholder
        ]
        packet[3] = checksum(seed: requestSeed, bytes: packet, count: 3)
        return packet
    }

    /// Builds a "Set VCP Feature" request for `vcp` / `value`.
    public static func setRequest(vcp: UInt8, value: UInt16) -> [UInt8] {
        var packet: [UInt8] = [
            0x80 | 4, // 0x84
            3,        // three data bytes: vcp, valueHi, valueLo
            vcp,
            UInt8(value >> 8),
            UInt8(value & 0xFF),
            0,        // checksum placeholder
        ]
        packet[5] = checksum(seed: requestSeed, bytes: packet, count: 5)
        return packet
    }

    /// Validates and decodes an 11-byte reply from the display.
    public static func parseReply(_ reply: [UInt8]) -> VCPValue? {
        guard reply.count >= replyLength else { return nil }
        guard reply[2] == replyOpcode else { return nil }
        let expected = checksum(seed: replySeed, bytes: reply, count: replyLength - 1)
        guard expected == reply[replyLength - 1] else { return nil }

        let maximum = UInt16(reply[6]) << 8 | UInt16(reply[7])
        let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
        return VCPValue(current: current, maximum: maximum)
    }
}

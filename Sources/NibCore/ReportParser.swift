/// Pen state decoded from one vendor report.
public struct PenState: Equatable, Sendable {
    /// Raw digitizer coordinates, 0...TabletID.maxX / 0...TabletID.maxY.
    public var x: UInt16
    public var y: UInt16
    /// Raw pressure, 0...TabletID.maxPressure.
    public var pressure: UInt16
    public var tip: Bool
    public var button1: Bool
    public var button2: Bool

    public init(x: UInt16, y: UInt16, pressure: UInt16, tip: Bool, button1: Bool, button2: Bool) {
        self.x = x
        self.y = y
        self.pressure = pressure
        self.tip = tip
        self.button1 = button1
        self.button2 = button2
    }
}

public enum TabletReport: Equatable, Sendable {
    case pen(PenState)
    case outOfRange
    /// The pressed express key (1...5), or nil when keys are released.
    case auxKey(Int?)
}

/// Decodes the 12-byte vendor report (ID 8) the tablet sends in full mode.
///
/// Layout: `08 <flags> <X u16 LE> <Y u16 LE> <pressure u16 LE> 00 00 00 00`.
/// flags: bit7 in range, bit6 express-key report, bit0 tip, bit1/bit2 pen buttons.
/// Express-key reports carry the key *index* in byte 4 (not a bitmask).
public enum ReportParser {
    public static let reportID: UInt8 = 0x08
    static let minimumLength = 8

    public static func parse(_ bytes: [UInt8]) -> TabletReport? {
        guard bytes.count >= minimumLength, bytes[0] == reportID else { return nil }
        let flags = bytes[1]

        if flags & 0x40 != 0 {
            let key = Int(bytes[4])
            return .auxKey(key == 0 ? nil : key)
        }
        guard flags & 0x80 != 0 else { return .outOfRange }

        return .pen(PenState(
            x: littleEndian(bytes[2], bytes[3]),
            y: littleEndian(bytes[4], bytes[5]),
            pressure: littleEndian(bytes[6], bytes[7]),
            tip: flags & 0x01 != 0,
            button1: flags & 0x02 != 0,
            button2: flags & 0x04 != 0
        ))
    }

    private static func littleEndian(_ low: UInt8, _ high: UInt8) -> UInt16 {
        UInt16(low) | UInt16(high) << 8
    }
}

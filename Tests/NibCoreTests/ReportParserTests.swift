import Testing
@testable import NibCore

/// Byte sequences captured from the user's tablet in full (vendor) mode.
@Suite("ReportParser")
struct ReportParserTests {
    @Test("hover: in range, no tip, no pressure")
    func hover() {
        let report = ReportParser.parse([0x08, 0x80, 0x0f, 0x6b, 0x28, 0x3a, 0x00, 0x00, 0, 0, 0, 0])
        #expect(report == .pen(PenState(x: 0x6b0f, y: 0x3a28, pressure: 0, tip: false, button1: false, button2: false)))
    }

    @Test("tip down at full pressure")
    func tipFullPressure() {
        let report = ReportParser.parse([0x08, 0x81, 0x85, 0x6a, 0x82, 0x3a, 0x00, 0x20, 0, 0, 0, 0])
        #expect(report == .pen(PenState(x: 0x6a85, y: 0x3a82, pressure: 8192, tip: true, button1: false, button2: false)))
    }

    @Test("pen button 1 while hovering")
    func penButton1() {
        let report = ReportParser.parse([0x08, 0x82, 0xdb, 0x65, 0xd6, 0x32, 0x00, 0x00, 0, 0, 0, 0])
        #expect(report == .pen(PenState(x: 0x65db, y: 0x32d6, pressure: 0, tip: false, button1: true, button2: false)))
    }

    @Test("pen button 2 while hovering")
    func penButton2() {
        let report = ReportParser.parse([0x08, 0x84, 0x44, 0x66, 0x14, 0x32, 0x00, 0x00, 0, 0, 0, 0])
        #expect(report == .pen(PenState(x: 0x6644, y: 0x3214, pressure: 0, tip: false, button1: false, button2: true)))
    }

    @Test("pen leaves proximity")
    func outOfRange() {
        #expect(ReportParser.parse([0x08, 0x00, 0x31, 0x6a, 0xb9, 0x31, 0x00, 0x00, 0, 0, 0, 0]) == .outOfRange)
    }

    @Test("aux key byte is an index, not a bitmask", arguments: [1, 2, 3, 4, 5])
    func auxKeyPressed(key: Int) {
        let report = ReportParser.parse([0x08, 0xe0, 0x01, 0x01, UInt8(key), 0, 0, 0, 0, 0, 0, 0])
        #expect(report == .auxKey(key))
    }

    @Test("aux key release")
    func auxKeyReleased() {
        #expect(ReportParser.parse([0x08, 0xe0, 0x01, 0x01, 0x00, 0, 0, 0, 0, 0, 0, 0]) == .auxKey(nil))
    }

    @Test("rejects reports that are not the vendor report", arguments: [
        [UInt8](),
        [0x08, 0x80, 0x0f],
        [0x0a, 0xc0, 0x98, 0x37, 0x36, 0x31, 0x00, 0x00],
    ])
    func rejectsForeignReports(bytes: [UInt8]) {
        #expect(ReportParser.parse(bytes) == nil)
    }
}

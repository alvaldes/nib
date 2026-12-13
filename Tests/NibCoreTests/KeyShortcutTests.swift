import Testing
@testable import NibCore

@Suite("KeyShortcut display")
struct KeyShortcutTests {
    @Test("modifiers use the macOS menu order ⌃⌥⇧⌘", arguments: [
        (KeyShortcut(keyCode: 0x06, modifiers: .command), "⌘Z"),
        (KeyShortcut(keyCode: 0x06, modifiers: [.command, .shift]), "⇧⌘Z"),
        (KeyShortcut(keyCode: 0x0E, modifiers: [.control, .option, .shift, .command]), "⌃⌥⇧⌘E"),
    ])
    func modifierOrder(shortcut: KeyShortcut, expected: String) {
        #expect(shortcut.displayString == expected)
    }

    @Test("named and symbol keys", arguments: [
        (KeyShortcut(keyCode: 0x31), "Space"),
        (KeyShortcut(keyCode: 0x21), "["),
        (KeyShortcut(keyCode: 0x1E), "]"),
        (KeyShortcut(keyCode: 0x12), "1"),
        (KeyShortcut(keyCode: 0x35), "Esc"),
        (KeyShortcut(keyCode: 0x7A), "F1"),
    ])
    func namedKeys(shortcut: KeyShortcut, expected: String) {
        #expect(shortcut.displayString == expected)
    }

    @Test("unknown key codes stay readable")
    func unknownKey() {
        #expect(KeyShortcut(keyCode: 0x0FFF).displayString == "Key 0xFFF")
    }
}

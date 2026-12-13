import Foundation
import Testing
@testable import NibCore

@Suite("ButtonMap")
struct ButtonMapTests {
    @Test("defaults: pen buttons click, express keys are drawing shortcuts")
    func defaults() {
        let map = ButtonMap.default
        #expect(map.binding(for: .pen(.button1)) == .mouse(.right))
        #expect(map.binding(for: .pen(.button2)) == .mouse(.middle))
        #expect(map.binding(for: .expressKey(1)) == .shortcut(KeyShortcut(keyCode: 0x06, modifiers: .command)))
        #expect(map.binding(for: .expressKey(2)) == .shortcut(KeyShortcut(keyCode: 0x06, modifiers: [.command, .shift])))
        #expect(map.binding(for: .expressKey(3)) == .shortcut(KeyShortcut(keyCode: 0x21)))
        #expect(map.binding(for: .expressKey(4)) == .shortcut(KeyShortcut(keyCode: 0x1E)))
        #expect(map.binding(for: .expressKey(5)) == .shortcut(KeyShortcut(keyCode: 0x31)))
    }

    @Test("unknown express keys resolve to none", arguments: [0, 6, -1])
    func unknownKey(key: Int) {
        #expect(ButtonMap.default.binding(for: .expressKey(key)) == ButtonMap.Binding.none)
    }

    @Test("store round-trips a customized map and falls back to defaults when missing")
    func storeRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ButtonMapStore(url: directory.appendingPathComponent("bindings.json"))

        #expect(store.load() == .default)

        var map = ButtonMap.default
        map.penButton2 = .shortcut(KeyShortcut(keyCode: 0x0E, modifiers: [.option]))
        map.expressKeys[0] = .none
        try store.save(map)
        #expect(store.load() == map)
    }

    @Test("a corrupt file falls back to defaults instead of crashing")
    func corruptFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("bindings.json")
        try Data("{not json".utf8).write(to: url)
        #expect(ButtonMapStore(url: url).load() == .default)
    }
}

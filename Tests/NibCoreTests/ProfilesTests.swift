import Foundation
import Testing
@testable import NibCore

@Suite("App profiles")
struct ProfilesTests {
    let krita = AppProfile(
        bundleID: "org.krita",
        name: "Krita",
        buttonMap: ButtonMap(penButton1: .mouse(.middle), penButton2: .none, expressKeys: [.none, .none, .none, .none, .none])
    )

    @Test("the frontmost app's profile wins, anything else uses the default map")
    func resolve() {
        let profiles = [krita]
        #expect(AppProfile.buttonMap(for: "org.krita", profiles: profiles, default: .default) == krita.buttonMap)
        #expect(AppProfile.buttonMap(for: "com.figma.Desktop", profiles: profiles, default: .default) == .default)
        #expect(AppProfile.buttonMap(for: nil, profiles: profiles, default: .default) == .default)
    }

    @Test("profiles round-trip through the store and default to none")
    func store() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = JSONStore(url: directory.appendingPathComponent("profiles.json"), defaultValue: [AppProfile]())
        #expect(store.load().isEmpty)
        try store.save([krita])
        #expect(store.load() == [krita])
    }
}

@Suite("BindingLatch")
struct BindingLatchTests {
    let space = ButtonMap.Binding.shortcut(KeyShortcut(keyCode: 0x31))
    let undo = ButtonMap.Binding.shortcut(KeyShortcut(keyCode: 0x06, modifiers: .command))

    @Test("release uses the binding captured at press, even if the map changed in between")
    func releaseMatchesPress() {
        var latch = BindingLatch()
        latch.press(.expressKey(5), binding: space)
        // The profile switched while the key was held; the release must still lift Space.
        #expect(latch.release(.expressKey(5), current: undo) == space)
    }

    @Test("release without a press falls back to the current binding, once")
    func releaseWithoutPress() {
        var latch = BindingLatch()
        #expect(latch.release(.expressKey(1), current: undo) == undo)
        latch.press(.pen(.button1), binding: space)
        #expect(latch.release(.pen(.button1), current: undo) == space)
        #expect(latch.release(.pen(.button1), current: undo) == undo)
    }
}

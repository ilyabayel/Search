import AppKit
import XCTest
@testable import Search

/// The keyboard on its way to the address field: every way of raising it asks
/// for the keys, what is typed before it has them is kept for it, and the
/// keys go only to the field over the page in front. Keys are sent through
/// the app, so its event monitor hears them first, as it does real ones.
@MainActor
final class AddressFocusTests: AddressFieldCase {
    /// The ways the field comes up, and whether the tab under it is a page.
    private var raises: [(name: String, raise: (Browser) -> Void)] {
        [
            ("⌘L", { $0.edit() }),
            ("⌘T", { $0.launch() }),
            ("⌘K", { $0.summon() }),
            ("an empty tab", { $0.newTab() }),
            ("an empty half", { $0.startSplit() }),
        ]
    }

    // MARK: - raising it

    func testEveryWayOfRaisingTheFieldGivesItTheKeys() async throws {
        for (name, raise) in raises {
            let field = try await window()
            XCTAssertNil(field.focusedField, name)
            raise(field.browser)
            try await field.wait("\(name): the field has the keys") { field.focusedField != nil }
            XCTAssertTrue(field.browser.fieldShowing, name)
        }
    }

    /// ⌘T, ⌘L and ⌘K over each other keep the keys in the field.
    func testChangingTheKeyKeepsTheKeysInTheField() async throws {
        let field = try await window()
        field.browser.launch()
        try await field.waitForFieldToSettle()
        for raise in [{ (b: Browser) in b.edit() }, { $0.summon() }, { $0.launch() }] {
            raise(field.browser)
            // Typed in the same turn, and once the field has settled.
            try field.send("a", code: 0)
            try await field.wait("the letter arrived") { field.browser.typed == "a" }
            try field.type("b", code: 11)
            XCTAssertEqual(field.browser.typed, "ab")
        }
    }

    /// The page's address comes up selected whole, so the first letter
    /// replaces it. Words left in an empty tab are carried on.
    func testWhatIsSelectedWhenTheFieldTakesTheKeys() async throws {
        let field = try await window()
        field.browser.edit()
        try await field.waitForField()
        let address = field.browser.typed
        XCTAssertFalse(address.isEmpty)
        let editor = try XCTUnwrap(field.window.firstResponder as? NSTextView)
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: address.utf16.count))
        field.browser.dismiss()

        let blank = field.browser.newTab()
        field.browser.typed = "otters"
        field.browser.select(field.home)
        try await field.wait("the field has gone") { field.focusedField == nil }
        field.browser.select(blank)
        try await field.waitForField()
        let again = try XCTUnwrap(field.window.firstResponder as? NSTextView)
        XCTAssertEqual(again.string, "otters")
        XCTAssertEqual(again.selectedRange(), NSRange(location: 6, length: 0))
    }

    // MARK: - letters typed before the field has the keys

    /// Typed in the same turn as the key that raises the field, before it is
    /// drawn: all of it lands there, in order, and none is typed twice.
    func testTheFirstLettersReachTheField() async throws {
        for (name, raise) in raises {
            let field = try await window()
            raise(field.browser)
            XCTAssertNil(field.focusedField, "\(name): not there yet")
            for (letter, code) in [("w", 13), ("x", 7), ("y", 16)] as [(String, UInt16)] {
                try field.send(letter, code: code)
            }
            try await field.wait("\(name): the letters arrived") { field.browser.typed == "wxy" }
        }
    }

    /// Return typed that early goes after the letters it belongs to.
    func testAnEarlyReturnWaitsForItsWords() async throws {
        let field = try await window()
        field.browser.launch()
        for (key, code) in [("w", 13), ("x", 7), ("\r", 36)] as [(String, UInt16)] {
            try field.send(key, code: code)
        }
        try await field.wait("a tab opened") { field.browser.tabs.count == 2 }
        XCTAssertEqual(field.browser.active?.address?.absoluteString, "http://127.0.0.1:9/main?q=wx")
        XCTAssertEqual(field.home.address, AddressFieldWindow.page("home"))
        field.assertClosed()
    }

    /// Shortcuts are never held, nor anything once the field has the keys, is
    /// down, or a tab is being renamed.
    func testOnlyTypingOnItsWayToTheFieldIsHeld() async throws {
        let field = try await window(drawn: false)
        let browser = field.browser
        let letter = try field.key("a", code: 0)
        browser.edit()
        XCTAssertFalse(browser.holdKey(try field.key("a", code: 0, .command)))
        XCTAssertFalse(browser.holdKey(try field.key("a", code: 0, .control)))
        XCTAssertTrue(browser.holdKey(letter))
        browser.fieldFocused(in: field.window)
        XCTAssertFalse(browser.holdKey(letter), "the field has the keys")

        browser.askFocus()
        browser.dismiss()
        XCTAssertFalse(browser.holdKey(letter), "the field is down")

        browser.edit()
        browser.beginTabRename(field.home)
        XCTAssertFalse(browser.holdKey(letter), "a tab is being renamed")
        browser.cancelTabEdit()
    }

    /// The field that never comes: the keys go where they would have gone,
    /// and none is held after that.
    func testKeysHeldForAFieldThatNeverComesAreLetGo() async throws {
        let field = try await window(drawn: false)
        let keys = KeyCatcher(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        field.window.contentView = keys
        XCTAssertTrue(field.window.makeFirstResponder(keys))
        field.browser.edit()
        let first = try field.key("a", code: 0)
        XCTAssertTrue(field.browser.holdKey(first))
        XCTAssertTrue(field.browser.holdKey(try field.key("b", code: 11)))
        XCTAssertEqual(keys.typed, "")
        try await field.wait("the keys were let go") { !keys.typed.isEmpty }
        XCTAssertEqual(keys.typed, "ab")
        XCTAssertFalse(field.browser.holdKey(first))
    }

    // MARK: - two windows

    /// Letters typed in one window while another's field is on its way.
    func testAHeldKeyStaysInItsWindow() async throws {
        let one = try await window("one")
        let two = try await window("two")
        one.browser.launch()
        two.browser.launch()
        try one.send("w", code: 13)
        try two.send("x", code: 7)
        try one.send("y", code: 16)
        try await one.wait("the letters arrived") { one.browser.typed == "wy" }
        try await two.wait("the letter arrived") { two.browser.typed == "x" }
        XCTAssertNotNil(one.focusedField)
        XCTAssertNotNil(two.focusedField)
    }

    private final class KeyCatcher: NSView {
        var typed = ""
        override var acceptsFirstResponder: Bool {
            true
        }
        override func keyDown(with event: NSEvent) {
            typed += event.characters ?? ""
        }
    }
}

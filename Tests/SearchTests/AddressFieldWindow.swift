import AppKit
import SwiftUI
import XCTest
@testable import Search

/// A browser in a real window kept off the screen, for pressing keys as the
/// app hands them over. Several can stand side by side, each with its own.
@MainActor
final class AddressFieldWindow {
    static func page(_ name: String) -> URL {
        var address = URLComponents()
        (address.scheme, address.host, address.port, address.path) = ("http", "127.0.0.1", 9, "/\(name)")
        guard let url = address.url else {
            preconditionFailure("not a page's name: \(name)")
        }
        return url
    }

    static let site = SearchSite(name: "Site", host: "site.example", template: "http://127.0.0.1:9/site?q=%s")

    let browser: Browser
    /// One page, in front.
    let home: Search.Tab
    let window: NSWindow

    /// Pass `drawn: false` for a browser alone, when no key is pressed.
    init(_ name: String = "home", record: WindowRecord? = nil, drawn: Bool = true) async throws {
        _ = NSApplication.shared
        browser = Browser(record: record ?? WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        home = browser.leaveOnePage(at: Self.page(name))
        window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: 900, height: 600),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        // One of the app's windows, to its event monitor and to the others.
        Browsers.register(browser)
        guard drawn else {
            return
        }
        window.contentView = NSHostingView(rootView: ContentView(browser: browser))
        window.orderFrontRegardless()
        try await wait("the window has its keys") {
            ContentView.keyHooks[ObjectIdentifier(self.browser)] != nil && self.browser.window === self.window
        }
    }

    func close() {
        ContentView.forget(browser)
        window.contentView = nil
        window.close()
        browser.window = nil
        browser.closeLeavingNoSession()
        Browsers.discard(browser)
    }

    /// A page beside the others, not in front.
    @discardableResult
    func addPage(_ name: String) -> Search.Tab {
        let tab = Search.Tab()
        tab.restore(url: Self.page(name), title: name.capitalized)
        browser.insert(tab, at: browser.tabs.count)
        return tab
    }

    /// The addresses in the row, "" for an empty tab.
    var row: [String] {
        browser.tabs.map { $0.address?.lastPathComponent ?? "" }
    }

    // MARK: - keys

    /// True when the window's own keys took it, before the field or the page.
    @discardableResult
    func press(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> Bool {
        let take = try XCTUnwrap(ContentView.keyHooks[ObjectIdentifier(browser)])
        return try take(key(characters, code: code, flags)) == nil
    }

    @discardableResult
    func escape() throws -> Bool {
        try press("\u{1b}", code: 53)
    }

    @discardableResult
    func commandW() throws -> Bool {
        try press("w", code: 13, .command)
    }

    /// The window's own keys first, then whatever in it has the keys.
    func type(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
        if try !press(characters, code: code, flags) {
            window.sendEvent(try key(characters, code: code, flags))
        }
    }

    /// Through the app, whose event monitor hears it first, as it does a real
    /// key. Its own window isn't in front, so the app hands it no further:
    /// for a key the monitor keeps, such as one held for the field.
    func send(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
        NSApp.sendEvent(try key(characters, code: code, flags))
    }

    /// ⌘ let go of, which only the event monitor hears.
    func letGoOfCommand() throws {
        NSApp.sendEvent(try key("", code: 55, type: .flagsChanged))
    }

    func key(
        _ characters: String,
        code: UInt16,
        _ flags: NSEvent.ModifierFlags = [],
        type: NSEvent.EventType = .keyDown
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: type,
            location: .zero,
            modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: code
        ))
    }

    // MARK: - the field

    /// The field that has the keys, if one does.
    var focusedField: AddressField.Field? {
        guard let editor = window.firstResponder as? NSTextView else {
            return nil
        }
        return editor.delegate as? AddressField.Field
    }

    func waitForField() async throws {
        try await wait("the field has the keys") { self.focusedField != nil }
    }

    /// The field has the keys and won't be asked to take them again: showing
    /// it asks a second time, a turn or two after the key that raised it.
    func waitForFieldToSettle() async throws {
        try await waitForField()
        try await Task.sleep(for: .milliseconds(200))
    }

    func wait(
        _ what: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        until ready: () -> Bool
    ) async throws {
        for _ in 0..<250 where !ready() {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(ready(), "never happened: \(what)", file: file, line: line)
    }

    func assertClosed(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(browser.editing, message, file: file, line: line)
        XCTAssertFalse(browser.launching, message, file: file, line: line)
        XCTAssertFalse(browser.summoning, message, file: file, line: line)
        XCTAssertNil(browser.siteChip, message, file: file, line: line)
        XCTAssertEqual(browser.typed, "", message, file: file, line: line)
    }
}

/// The settings the address field reads, put as these tests need them and
/// back as they were.
@MainActor
struct AddressFieldPrefs {
    private let restore: () -> Void

    init() {
        let prefs = Shared.prefs
        let field = (prefs.floatingNewTab, prefs.fieldOnWindow, prefs.addressLine, prefs.floatingAddressOnCommand)
        let tabs = (prefs.splitView, prefs.usesTabGroups, prefs.mirrorsTabs, prefs.movesLivePages)
        let keys = (prefs.newTabEveryTime, prefs.closeUnderField, prefs.returnTakesTop, prefs.arcTabPopup)
        let more = (prefs.searchesSites, prefs.peekStays, prefs.usesSpaces, prefs.homeTiles)
        let last = (prefs.keepWindowAfterLast, prefs.newTabsArePrivate, prefs.escapeStopsLoading)
        let engine = (prefs.engine, prefs.customEngine)
        restore = {
            (prefs.engine, prefs.customEngine) = engine
            (prefs.floatingNewTab, prefs.fieldOnWindow, prefs.addressLine, prefs.floatingAddressOnCommand) = field
            (prefs.splitView, prefs.usesTabGroups, prefs.mirrorsTabs, prefs.movesLivePages) = tabs
            (prefs.newTabEveryTime, prefs.closeUnderField, prefs.returnTakesTop, prefs.arcTabPopup) = keys
            (prefs.searchesSites, prefs.peekStays, prefs.usesSpaces, prefs.homeTiles) = more
            (prefs.keepWindowAfterLast, prefs.newTabsArePrivate, prefs.escapeStopsLoading) = last
        }
        (prefs.floatingNewTab, prefs.fieldOnWindow, prefs.addressLine) = (true, false, false)
        (prefs.splitView, prefs.usesTabGroups, prefs.mirrorsTabs, prefs.movesLivePages) = (true, true, false, false)
        (prefs.newTabEveryTime, prefs.closeUnderField, prefs.returnTakesTop) = (false, false, false)
        (prefs.arcTabPopup, prefs.searchesSites, prefs.peekStays) = (false, true, false)
        (prefs.keepWindowAfterLast, prefs.newTabsArePrivate, prefs.escapeStopsLoading) = (false, false, false)
        prefs.homeTiles = false
        // Nothing typed here is searched for anywhere, nor suggested on.
        (prefs.engine, prefs.customEngine) = (.custom, "http://127.0.0.1:9/main?q=%s")
    }

    func putBack() {
        restore()
    }
}

/// A suite of the address field: its settings, and the windows it opens closed
/// after each test with no session left behind.
@MainActor
class AddressFieldCase: XCTestCase {
    private var prefs: AddressFieldPrefs?
    private var open: [AddressFieldWindow] = []

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() async throws {
        try await super.setUp()
        prefs = AddressFieldPrefs()
    }

    override func tearDown() async throws {
        open.forEach { $0.close() }
        open = []
        prefs?.putBack()
        prefs = nil
        try await super.tearDown()
    }

    func window(_ name: String = "home", drawn: Bool = true) async throws -> AddressFieldWindow {
        let made = try await AddressFieldWindow(name, drawn: drawn)
        open.append(made)
        return made
    }
}

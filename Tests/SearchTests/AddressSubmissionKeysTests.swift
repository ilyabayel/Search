import AppKit
import SwiftUI
import XCTest
@testable import Search

/// The keys and the pointer that send the address field somewhere, pressed in
/// a real window kept off the screen: each asks for its own way of going.
/// Where each way goes is in AddressSubmissionTests.
@MainActor
final class AddressSubmissionKeysTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private let page = URL(string: "http://127.0.0.1:9/page")!

    func testReturnSendsThePageThere() async throws {
        try await withField { browser, home, window in
            try self.press("\r", to: browser, in: window)
            XCTAssertEqual(home.address?.absoluteString, "https://fresh.example/story")
            XCTAssertEqual(browser.tabs.count, 1)
            XCTAssertFalse(browser.editing)
        }
    }

    func testCommandReturnOpensATabBehind() async throws {
        for keypad in [false, true] {
            try await withField { browser, home, window in
                try self.press("\r", code: keypad ? 76 : 36, .command, to: browser, in: window)
                XCTAssertEqual(home.address, self.page)
                XCTAssertEqual(browser.tabs.last?.address?.absoluteString, "https://fresh.example/story")
                XCTAssertEqual(browser.tabs.count, 2)
                XCTAssertEqual(browser.activeID, home.id)
            }
        }
    }

    func testShiftCommandReturnOpensATabInFront() async throws {
        try await withField { browser, home, window in
            try self.press("\r", [.command, .shift], to: browser, in: window)
            XCTAssertEqual(home.address, self.page)
            XCTAssertEqual(browser.tabs.count, 2)
            XCTAssertEqual(browser.active?.address?.absoluteString, "https://fresh.example/story")
        }
    }

    func testShiftReturnSearchesItsOwnEngine() async throws {
        try await withField { browser, home, window in
            try self.press("\r", .shift, to: browser, in: window)
            XCTAssertEqual(home.address?.absoluteString, "http://127.0.0.1:9/shift?q=fresh.example%2Fstory")
            XCTAssertEqual(browser.tabs.count, 1)
            XCTAssertFalse(browser.editing)
        }
    }

    func testShiftReturnIsReturnWithNoEngineOfItsOwn() async throws {
        try await withField { browser, home, window in
            browser.prefs.shiftEngine = nil
            try self.press("\r", .shift, to: browser, in: window)
            XCTAssertEqual(home.address?.absoluteString, "https://fresh.example/story")
        }
    }

    /// With the keys elsewhere in the window, they aren't the field's.
    func testTheKeysAreTheFieldsAlone() async throws {
        for flags: NSEvent.ModifierFlags in [.command, [.command, .shift], .shift] {
            try await withField { browser, home, window in
                window.makeFirstResponder(nil)
                try self.press("\r", flags, to: browser, in: window)
                XCTAssertEqual(home.address, self.page)
                XCTAssertEqual(browser.tabs.count, 1)
            }
        }
    }

    /// The field menu's Paste and Go.
    func testPasteAndGoSendsThePageThere() async throws {
        try await withField { browser, home, window in
            let pasted = try XCTUnwrap(URL(string: "http://127.0.0.1:9/pasted"))
            let field = try XCTUnwrap(self.addressField(in: XCTUnwrap(window.contentView)))
            field.pasteAndGo?(pasted)
            XCTAssertEqual(home.address, pasted)
            XCTAssertFalse(browser.editing)
        }
    }

    /// The row under the pointer, not the one the keys are on. The list
    /// alone, as the address bar hangs it: every presentation draws this one.
    func testAClickTakesTheRowUnderIt() async throws {
        try await withField { browser, home, _ in
            let visited = URL(string: "http://127.0.0.1:9/visited")!
            browser.history.record(visited, title: "Kettlebell club")
            defer { browser.history.forget(History.identity(for: visited)) }
            browser.typed = "kettlebell"
            XCTAssertEqual(browser.offers.first?.url, visited)
            browser.picked = 1
            let list = NSWindow(
                contentRect: NSRect(x: -20000, y: -20000, width: 500, height: 200),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            list.isReleasedWhenClosed = false
            list.contentView = NSHostingView(
                rootView: Omnibox(browser: browser, over: true, listOnly: 500)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            )
            list.orderFrontRegardless()
            defer {
                list.contentView = nil
                list.close()
            }
            // From the top of the list down, until a row answers: the first.
            for y in stride(from: 192.0, through: 120, by: -8) where browser.editing {
                try await self.click(NSPoint(x: 250, y: y), in: list)
            }
            XCTAssertEqual(home.address, visited)
            XCTAssertFalse(browser.editing)
        }
    }

    // MARK: - a window

    private func withField(_ body: (Browser, Search.Tab, NSWindow) async throws -> Void) async throws {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let saved = (prefs.shiftEngine, prefs.shiftCustom, prefs.addressLine, prefs.splitView)
        (prefs.shiftEngine, prefs.shiftCustom) = (.custom, "http://127.0.0.1:9/shift?q=%s")
        (prefs.addressLine, prefs.splitView) = (false, false)
        let browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        let home = browser.leaveOnePage(at: page)
        let window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: 900, height: 600),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(browser: browser))
        window.orderFrontRegardless()
        defer {
            ContentView.forget(browser)
            window.contentView = nil
            window.close()
            browser.closeLeavingNoSession()
            (prefs.shiftEngine, prefs.shiftCustom, prefs.addressLine, prefs.splitView) = saved
        }
        let content = try XCTUnwrap(window.contentView)
        try await wait { ContentView.keyHooks[ObjectIdentifier(browser)] != nil }
        browser.edit()
        try await wait {
            self.addressField(in: content)?.currentEditor().map { $0 === window.firstResponder } == true
        }
        browser.typed = "fresh.example/story"
        try await body(browser, home, window)
    }

    private func wait(until ready: () -> Bool) async throws {
        for _ in 0..<250 where !ready() {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(ready(), "the field never had the keys")
    }

    /// As the app hands a key over: the window's own keys first, then the field.
    private func press(
        _ characters: String,
        code: UInt16 = 36,
        _ flags: NSEvent.ModifierFlags = [],
        to browser: Browser,
        in window: NSWindow
    ) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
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
        let take = try XCTUnwrap(ContentView.keyHooks[ObjectIdentifier(browser)])
        if let left = take(event) {
            window.firstResponder?.keyDown(with: left)
        }
    }

    private func click(_ point: NSPoint, in window: NSWindow) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            ))
            // Through the app's queue, which the click's gesture reads.
            NSApp.postEvent(event, atStart: true)
            let queued = try XCTUnwrap(NSApp.nextEvent(
                matching: .any,
                until: .distantPast,
                inMode: .default,
                dequeue: true
            ))
            NSApp.sendEvent(queued)
            try await Task.sleep(for: .milliseconds(60))
        }
        try await Task.sleep(for: .milliseconds(120))
    }

    private func addressField(in view: NSView) -> AddressField.Field? {
        if let field = view as? AddressField.Field {
            return field
        }
        return view.subviews.compactMap { addressField(in: $0) }.first
    }
}

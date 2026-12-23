import AppKit
import XCTest
@testable import Search

/// What went wrong while the address field's state was spread over the
/// window (#2771), one test for each. No window is drawn.
@MainActor
final class AddressFieldBugTests: XCTestCase {
    private let page = URL(string: "http://127.0.0.1:9/page")!
    private let peeked = URL(string: "http://127.0.0.1:9/peeked")!
    private let visited = URL(string: "http://127.0.0.1:9/visited")!
    private let site = SearchSite(name: "Site", host: "site.example", template: "http://127.0.0.1:9/site?q=%s")
    private var undo: [() -> Void] = []
    private var browser: Browser!
    private var home: Search.Tab!

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() async throws {
        _ = NSApplication.shared
        set(\.floatingNewTab, true)
        set(\.splitView, true)
        set(\.usesSpaces, true)
        set(\.usesTabGroups, true)
        set(\.searchesSites, true)
        for off in [\Preferences.addressLine, \.newTabsArePrivate, \.returnTakesTop, \.arcTabPopup, \.engineSuggests,
                    \.mirrorsTabs, \.newTabEveryTime] {
            set(off, false)
        }
        // Nothing typed here leaves the Mac.
        set(\.engine, .custom)
        set(\.customEngine, "http://127.0.0.1:9/main?q=%s")
        set(\.shiftEngine, .custom)
        set(\.shiftCustom, "http://127.0.0.1:9/shift?q=%s")
        browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        browser.history.record(visited, title: "Kettlebell club")
        // One page, whatever the window came up with.
        let before = browser.tabs
        home = Search.Tab()
        home.restore(url: page, title: "Page")
        browser.insert(home, at: browser.tabs.count)
        before.forEach { browser.close($0) }
        browser.select(home)
        XCTAssertEqual(browser.tabs.map(\.id), [home.id])
    }

    override func tearDown() async throws {
        browser.history.forget(History.identity(for: visited))
        browser.tabs.forEach { browser.close($0) }
        browser.closeAll()
        browser = nil
        home = nil
        undo.reversed().forEach { $0() }
        undo = []
    }

    // MARK: - words lost, or back in the wrong place

    func testPrivateWordsStayOutOfARegularPage() throws {
        let secret = browser.newShyTab()
        secret.restore(url: visited, title: "Private")
        browser.select(secret)
        browser.launch()
        browser.typed = "violet fern"
        browser.dismiss()

        browser.select(home)
        browser.launch()
        XCTAssertTrue(browser.launching)
        XCTAssertEqual(browser.typed, "")
        browser.dismiss()

        browser.select(secret)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern", "they waited for the next private one")
    }

    /// With suggestions on, the engine was asked by itself.
    func testPrivateWordsAreNotSentFromARegularPage() async throws {
        let server = try LocalPageServer([:])
        defer { server.stop() }
        let saved = Store.settings.object(forKey: "suggest.testURL")
        undo.append { Store.settings.set(saved, forKey: "suggest.testURL") }
        Store.settings.set(server.url("/").absoluteString + "%s", forKey: "suggest.testURL")
        set(\.engineSuggests, true)
        let secret = browser.newShyTab()
        secret.restore(url: visited, title: "Private")
        browser.select(secret)
        browser.launch()
        browser.typed = "violet fern"
        browser.dismiss()

        browser.select(home)
        browser.launch()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(server.requests, [])

        // The same words typed here are asked about, so the silence means something.
        browser.typed = "violet fern"
        for _ in 0..<100 where server.requests.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(server.requests, ["/violet fern"])
    }

    func testWordsWaitInEachHalfOfASplit() throws {
        let left = browser.newTab()
        browser.typed = "left words"
        browser.startSplit()
        let right = try XCTUnwrap(browser.active)
        XCTAssertNotEqual(right.id, left.id)
        browser.typed = "right words"
        browser.focusPane(left)
        XCTAssertEqual(browser.typed, "left words")
        browser.focusPane(right)
        XCTAssertEqual(browser.typed, "right words")
    }

    func testWordsWaitThroughASwitchOfSpace() throws {
        try inSpaces { first, second in
            browser.switchSpace(to: first)
            let blank = browser.newTab()
            browser.typed = "unfinished"
            browser.switchSpace(to: second)
            XCTAssertEqual(browser.typed, "")
            browser.switchSpace(to: first)
            XCTAssertEqual(browser.activeID, blank.id)
            XCTAssertEqual(browser.typed, "unfinished")
        }
    }

    func testWordsThatPickedATabOrRanACommandAreUsedUp() {
        let blank = browser.newTab()
        browser.summon()
        browser.typed = "page"
        browser.submit()
        XCTAssertEqual(browser.activeID, home.id)
        browser.select(blank)
        XCTAssertEqual(browser.typed, "")

        browser.typed = "settings"
        browser.submit()
        XCTAssertEqual(browser.active?.page?.kind, .settings)
        browser.select(blank)
        XCTAssertEqual(browser.typed, "")
    }

    // MARK: - opened in the wrong place

    func testAChoiceOverAPeekChangesThePeek() throws {
        let choices: [(Browser) throws -> Void] = [
            { [visited] in $0.take(try XCTUnwrap($0.offers.first { $0.url == visited })) },
            { _ = $0.submitToShiftEngine() },
        ]
        for choose in choices {
            browser.peek(peeked, from: home)
            let peek = try XCTUnwrap(browser.peekTab)
            browser.edit()
            browser.typed = "kettlebell"
            try choose(browser)
            XCTAssertNotEqual(peek.address, peeked, "the peek went")
            XCTAssertEqual(home.address, page, "the page under it stayed")
            browser.closePeek()
        }
    }

    func testShiftReturnInTabSearchLeavesThePage() {
        browser.summon()
        browser.typed = "otters"
        XCTAssertTrue(browser.submitToShiftEngine())
        XCTAssertEqual(home.address, page)
        XCTAssertNotEqual(browser.activeID, home.id)
        XCTAssertEqual(browser.active?.address?.absoluteString, "http://127.0.0.1:9/shift?q=otters")
    }

    func testCommandReturnWithASiteOpensInFrontInNoGroup() {
        browser.addTabGroup(containing: home)
        browser.launch()
        browser.siteChip = site
        browser.typed = "otters"
        browser.submit(aside: true)
        XCTAssertNotEqual(browser.activeID, home.id)
        XCTAssertEqual(browser.active?.address?.absoluteString, "http://127.0.0.1:9/site?q=otters")
        XCTAssertNil(browser.active?.groupID)
    }

    /// A tab's own editor, a small window and the launcher have no site.
    func testTheSiteInTheFieldIsForItsOwnWords() {
        browser.edit()
        browser.siteChip = site
        browser.beginTabEdit(home, card: false)
        browser.tabDraft = "otters"
        browser.commitTabEdit()
        XCTAssertEqual(home.address?.absoluteString, "http://127.0.0.1:9/main?q=otters")
    }

    func testAnOwnPageClickedInTabSearchHasATabOfItsOwn() throws {
        let blank = browser.newTab()
        browser.summon()
        browser.typed = "search://history"
        browser.take(try XCTUnwrap(browser.offers.first))
        XCTAssertEqual(browser.active?.page?.kind, .history)
        XCTAssertNotEqual(browser.activeID, blank.id)
        XCTAssertTrue(blank.isBlank)
    }

    // MARK: - left in the wrong mode

    func testASwitchOfSpaceClosesTheField() throws {
        try inSpaces { first, second in
            for raise in [{ $0.launch() }, { $0.summon() }] as [(Browser) -> Void] {
                browser.switchSpace(to: first)
                browser.select(home)
                raise(browser)
                browser.switchSpace(to: second)
                XCTAssertTrue(browser.active?.isBlank == true)
                XCTAssertFalse(browser.launching)
                XCTAssertFalse(browser.summoning)
                XCTAssertEqual(browser.fieldMode, .blank)
            }
        }
    }

    func testTabSearchOutlastsThePeekItWasRaisedOver() {
        browser.peek(peeked, from: home)
        browser.edit()
        browser.summon()
        browser.typed = "otters"
        browser.closePeek()
        XCTAssertTrue(browser.summoning)
        XCTAssertEqual(browser.typed, "otters")
    }

    func testAWalkDownTabSearchEndsWithTheKeyThatReplacesIt() {
        let other = browser.newTab()
        other.restore(url: visited, title: "Other")
        browser.select(home)
        let tabs = browser.tabs.map(\.id)
        browser.summon()
        browser.stepSummon()
        browser.launch()
        browser.landSummon()
        XCTAssertEqual(browser.tabs.map(\.id), tabs, "letting go of ⌘ opens nothing")
        XCTAssertTrue(browser.launching)
    }

    /// Words with nowhere to go leave ⌘K up, so the next Return spares the page.
    func testReturnRefusedInTabSearchLeavesItUp() {
        browser.summon()
        browser.typed = "\n"
        browser.submit()
        XCTAssertTrue(browser.summoning)
        browser.typed = "http://127.0.0.1:9/typed"
        browser.submit()
        XCTAssertEqual(home.address, page)
    }

    // MARK: - set up

    /// A preference for this test alone.
    private func set<Value>(_ path: ReferenceWritableKeyPath<Preferences, Value>, _ value: Value) {
        let saved = Shared.prefs[keyPath: path]
        undo.append { Shared.prefs[keyPath: path] = saved }
        Shared.prefs[keyPath: path] = value
    }

    /// The window's space and a second one, with an empty tab in front.
    private func inSpaces(_ body: (UUID, UUID) throws -> Void) throws {
        let first = browser.spaceID
        browser.addSpace(named: "Second")
        let second = browser.spaceID
        XCTAssertNotEqual(first, second)
        defer {
            browser.switchSpace(to: first)
            if let space = browser.spaces.first(where: { $0.id == second }) { browser.deleteSpace(space.id) }
        }
        try body(first, second)
    }
}

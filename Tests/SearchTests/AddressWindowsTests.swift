import AppKit
import XCTest
@testable import Search

/// Two windows, each with its own address field: what is typed, picked or put
/// away in one never reaches the other, and a tab moved between them carries
/// its own words and nothing else.
@MainActor
final class AddressWindowsTests: AddressFieldCase {
    /// What a window's field is and holds.
    private struct State: Equatable {
        let mode: Browser.FieldMode
        let showing, editing, launching, summoning, cycling, inline: Bool
        let typed: String
        let offers: [Suggestion]
        let picked: Int?
        let site: SearchSite?
        let front: Search.Tab.ID?
        let drafts: [String]
        let asked: Int

        @MainActor init(_ browser: Browser) {
            mode = browser.fieldMode
            showing = browser.fieldShowing
            editing = browser.editing
            launching = browser.launching
            summoning = browser.summoning
            cycling = browser.cycling
            inline = browser.editingInline
            typed = browser.typed
            offers = browser.offers
            picked = browser.picked
            site = browser.siteChip
            front = browser.activeID
            drafts = browser.tabs.map(\.draft)
            asked = browser.focusRequest
        }
    }

    // MARK: - side by side

    /// Everything done to one field, with each kind of field up in the other.
    func testNothingDoneInOneWindowReachesTheOther() async throws {
        let raises: [(String, (Browser) -> Void)] = [
            ("⌘L", { $0.edit() }),
            ("⌘T", { $0.launch() }),
            ("⌘K", { $0.summon() }),
            ("an empty tab", { $0.newTab() }),
            ("an empty half", { $0.startSplit() }),
            ("a site", {
                $0.edit()
                $0.siteChip = AddressFieldWindow.site
            }),
        ]
        for (name, raise) in raises {
            let one = try await window("one", drawn: false)
            let two = try await window("two", drawn: false)
            one.addPage("beside")
            raise(two.browser)
            two.browser.typed = "theirs"
            let before = State(two.browser)
            let browser = one.browser
            for act in [{ browser.launch() }, { browser.edit() }, { browser.summon() }] {
                act()
                browser.typed = "mine"
                browser.walk(1)
                browser.siteChip = AddressFieldWindow.site
                browser.dismiss()
                browser.dismiss()
                XCTAssertEqual(State(two.browser), before, name)
            }
            browser.newTab()
            browser.typed = "mine"
            browser.closeFront()
            browser.startSplit()
            browser.typed = "mine"
            browser.dismiss()
            browser.edit()
            browser.typed = "http://127.0.0.1:9/gone"
            browser.submit()
            XCTAssertEqual(State(two.browser), before, name)
            XCTAssertEqual(two.row.first, "two")
        }
    }

    /// The words ⌘T was put away with come back in their own window only.
    func testTheNextNewTabFieldHasItsOwnWindowsWords() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        one.browser.launch()
        one.browser.typed = "mine"
        one.browser.dismiss()
        two.browser.launch()
        XCTAssertEqual(two.browser.typed, "")
        two.browser.typed = "theirs"
        two.browser.dismiss()
        one.browser.launch()
        XCTAssertEqual(one.browser.typed, "mine")
        two.browser.launch()
        XCTAssertEqual(two.browser.typed, "theirs")
    }

    /// Keys, Escape and ⌘W act on the window they are pressed in, though the
    /// other was raised last.
    func testKeysActOnTheirOwnWindow() async throws {
        let one = try await window("one")
        let two = try await window("two")
        one.browser.edit()
        try await one.waitForFieldToSettle()
        two.browser.launch()
        try await two.waitForFieldToSettle()
        XCTAssertNotNil(one.focusedField, "each window's field has its window's keys")

        try one.type("m", code: 46)
        try two.type("t", code: 17)
        try one.type("n", code: 45)
        XCTAssertEqual(one.browser.typed, "mn")
        XCTAssertEqual(two.browser.typed, "t")

        try one.type("\u{1b}", code: 53)
        one.browser.picked = nil
        try one.type("\u{1b}", code: 53)
        one.assertClosed()
        XCTAssertTrue(two.browser.launching)
        XCTAssertEqual(two.browser.typed, "t")

        try one.type("l", code: 37, .command)
        XCTAssertTrue(one.browser.editing)
        try two.type("w", code: 13, .command)
        two.assertClosed()
        XCTAssertTrue(one.browser.editing)
        XCTAssertEqual(one.browser.tabs.count, 1)
        XCTAssertEqual(two.browser.tabs.count, 1)
    }

    /// ⌘ let go of after a walk in one window's ⌘K, with ⌘K up in the other.
    func testAWalkEndsInItsOwnWindow() async throws {
        let one = try await window("one")
        let two = try await window("two")
        let beside = one.addPage("beside")
        two.addPage("beside")
        for field in [one, two] {
            field.browser.summon()
        }
        one.browser.stepSummon()
        one.browser.picked = 0
        try two.letGoOfCommand()
        XCTAssertTrue(one.browser.cycling)
        XCTAssertTrue(two.browser.summoning)
        XCTAssertEqual(two.browser.activeID, two.home.id)
        try one.letGoOfCommand()
        XCTAssertEqual(one.browser.activeID, beside.id)
        XCTAssertTrue(two.browser.summoning)
    }

    // MARK: - tabs moved to another window

    /// An empty tab in front takes its words along, and the field of neither
    /// window keeps the other's.
    func testAnEmptyTabTakesItsWordsToTheOtherWindow() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        let blank = one.browser.newTab()
        one.browser.typed = "mine"
        two.browser.edit()
        two.browser.typed = "theirs"

        one.browser.moveToWindow(blank, two.browser)
        XCTAssertEqual(one.row, ["one"])
        one.assertClosed()
        XCTAssertEqual(two.browser.activeID, blank.id)
        XCTAssertEqual(two.browser.typed, "mine")
        XCTAssertEqual(two.browser.fieldMode, .blank)
        XCTAssertFalse(two.browser.editing)

        two.browser.select(two.home)
        XCTAssertEqual(blank.draft, "mine")
        two.assertClosed()
    }

    /// A tab moved from behind changes nothing in the field it leaves.
    func testATabMovedFromBehindLeavesTheFieldAlone() async throws {
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }, { $0.summon() }] {
            let one = try await window("one", drawn: false)
            let two = try await window("two", drawn: false)
            let behind = one.addPage("behind")
            raise(one.browser)
            one.browser.typed = "mine"
            let mode = one.browser.fieldMode
            one.browser.moveToWindow(behind, two.browser)
            XCTAssertEqual(one.browser.fieldMode, mode)
            XCTAssertTrue(one.browser.editing)
            XCTAssertEqual(one.browser.typed, "mine")
            XCTAssertEqual(one.row, ["one"])
            XCTAssertEqual(two.browser.activeID, behind.id)
            two.assertClosed()
        }
    }

    /// The page under a field moved away takes no field with it, and leaves
    /// none over the page that comes forward.
    func testAPageMovedFromUnderItsFieldLeavesNoField() async throws {
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }, { $0.summon() }] {
            let one = try await window("one", drawn: false)
            let two = try await window("two", drawn: false)
            let behind = one.addPage("behind")
            raise(one.browser)
            one.browser.typed = "mine"
            one.browser.moveToWindow(one.home, two.browser)
            XCTAssertEqual(one.browser.activeID, behind.id)
            one.assertClosed()
            XCTAssertEqual(two.browser.activeID, one.home.id)
            two.assertClosed()
        }
    }

    /// Arriving over an empty tab with words, which keeps them.
    func testATabArrivingLeavesAnEmptyTabsWords() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        let blank = two.browser.newTab()
        two.browser.typed = "theirs"
        let behind = one.addPage("behind")
        one.browser.moveToWindow(behind, two.browser)
        XCTAssertEqual(two.browser.activeID, behind.id)
        two.assertClosed()
        XCTAssertTrue(two.browser.tabs.contains { $0 === blank })
        two.browser.select(blank)
        XCTAssertEqual(two.browser.typed, "theirs")
    }

    // MARK: - tabs moved to another space

    /// From behind, the field stays as it is. From in front, the window goes
    /// along, and the field comes to nothing.
    func testATabMovedToAnotherSpace() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        let browser = one.browser
        let spaces = browser.spaces
        defer { browser.spaces = spaces }
        browser.prefs.usesSpaces = true
        let away = UUID()
        browser.spaces = [
            Space(id: browser.spaceID, name: "First", colour: 0),
            Space(id: away, name: "Away", colour: 1),
        ]
        let behind = one.addPage("behind")
        one.addPage("stays")
        two.browser.edit()
        two.browser.typed = "theirs"
        let other = State(two.browser)

        browser.edit()
        browser.typed = "mine"
        browser.move(behind, toSpace: away)
        XCTAssertEqual(one.row, ["one", "stays"])
        XCTAssertEqual(browser.fieldMode, .thisTab)
        XCTAssertEqual(browser.typed, "mine")

        browser.move(one.home, toSpace: away)
        XCTAssertEqual(browser.spaceID, away)
        XCTAssertEqual(browser.activeID, one.home.id)
        one.assertClosed()
        XCTAssertEqual(State(two.browser), other)
    }

    // MARK: - tabs in every window

    /// The same tabs in both windows, each with its own field over them. A tab
    /// closed in one closes in the other, and only a field over it goes.
    func testTheSameTabsInBothWindowsKeepTheirOwnFields() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        one.browser.prefs.mirrorsTabs = true
        for field in [one, two] {
            field.browser.joinTwins()
        }
        one.browser.publishTwins()
        let opened = one.addPage("opened")
        one.browser.publishTwins()
        let twin = try XCTUnwrap(two.browser.tabs.first { $0.address == opened.address })

        one.browser.edit()
        one.browser.typed = "mine"
        two.browser.edit()
        two.browser.typed = "theirs"
        XCTAssertEqual(one.browser.typed, "mine")

        one.browser.close(opened)
        one.browser.publishTwins()
        XCTAssertFalse(two.browser.tabs.contains { $0 === twin })
        XCTAssertEqual(two.browser.typed, "theirs", "closed from behind it")
        XCTAssertTrue(two.browser.editing)

        let again = one.addPage("again")
        one.browser.publishTwins()
        let second = try XCTUnwrap(two.browser.tabs.first { $0.address == again.address })
        two.browser.select(second)
        two.browser.edit()
        two.browser.typed = "theirs"
        one.browser.close(again)
        one.browser.publishTwins()
        two.assertClosed("the page under it closed")
        XCTAssertEqual(one.browser.typed, "mine")
        XCTAssertTrue(one.browser.editing)
    }

    /// An empty tab is its window's own: its words are never in the other's row.
    func testAnEmptyTabsWordsStayInItsWindow() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        one.browser.prefs.mirrorsTabs = true
        for field in [one, two] {
            field.browser.joinTwins()
        }
        one.browser.newTab()
        one.browser.typed = "mine"
        let before = State(two.browser)
        one.browser.publishTwins()
        one.browser.select(one.home)
        one.browser.publishTwins()
        XCTAssertEqual(State(two.browser), before)
        XCTAssertFalse(two.browser.tabs.contains { $0.isBlank })
    }

    /// The page picked in this window comes from the other, whose field, up
    /// over it, stays there with its words.
    func testAPageTakenFromTheOtherWindowLeavesItsField() async throws {
        let one = try await window("one", drawn: false)
        let two = try await window("two", drawn: false)
        one.browser.prefs.mirrorsTabs = true
        one.browser.prefs.movesLivePages = true
        for field in [one, two] {
            field.browser.joinTwins()
        }
        one.browser.publishTwins()
        let live = one.home
        _ = live.web
        let twin = try XCTUnwrap(two.browser.tabs.first { $0.address == live.address })
        XCTAssertTrue(twin.asleep)
        one.browser.edit()
        one.browser.typed = "mine"
        XCTAssertNotNil(two.browser.livePage(of: twin))

        two.browser.select(twin, taking: true)
        XCTAssertTrue(two.browser.active === live, "the page itself came over")
        two.assertClosed()
        XCTAssertTrue(one.browser.active === twin)
        XCTAssertTrue(one.browser.editing)
        XCTAssertEqual(one.browser.typed, "mine")
    }

    // MARK: - windows traded

    /// Two profiles sharing a window trade places with a field up in each:
    /// each browser keeps its own, and its keys follow it to its new window.
    func testBrowsersTradingWindowsKeepTheirFields() async throws {
        let one = Browser(record: WindowRecord()), two = Browser(record: WindowRecord())
        for (browser, name) in [(one, "one"), (two, "two")] {
            browser.welcoming = false
            browser.newsShowing = false
            _ = browser.leaveOnePage(at: AddressFieldWindow.page(name))
            browser.tucked = true
        }
        Browsers.open(one, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        Browsers.open(two, frame: NSRect(x: 50, y: 50, width: 700, height: 500))
        defer {
            for browser in [one, two] {
                browser.tabs.forEach { browser.close($0) }
                browser.writeSession(now: true)
                Browsers.discard(browser)
            }
        }
        let first = try XCTUnwrap(one.window), second = try XCTUnwrap(two.window)
        one.edit()
        one.typed = "mine"
        two.launch()
        two.typed = "theirs"
        let before = (mine: State(one), theirs: State(two))

        Browsers.rehost(two, over: one)
        first.contentView.map { _ in Browsers.slot(of: first)?.endMove() }
        XCTAssertTrue(two.window === first && one.window === second)
        for (browser, state) in [(one, before.mine), (two, before.theirs)] {
            XCTAssertEqual(browser.fieldMode, state.mode)
            XCTAssertEqual(browser.typed, state.typed)
            XCTAssertEqual(browser.activeID, state.front)
        }
        one.picked = nil
        one.dismiss()
        XCTAssertFalse(one.editing)
        XCTAssertTrue(two.launching)
        XCTAssertEqual(two.typed, "theirs")
    }
}

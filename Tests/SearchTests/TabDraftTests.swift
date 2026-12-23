import AppKit
import WebKit
import XCTest
@testable import Search

/// Words typed into an empty tab and not sent: which wait there while
/// another tab is in front, which tabs may be used again or closed, and that
/// each tab gets its own words back. NewTabAndEscapeTests and
/// LastTabNewTabTests hold the first cases of each.
@MainActor
final class TabDraftTests: XCTestCase {
    private let page = URL(string: "http://127.0.0.1:9/page")!
    private let next = URL(string: "http://127.0.0.1:9/next")!

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    // MARK: - leaving and coming back

    func testWordsWaitInTheirTabAndComeBack() throws {
        let ways: [(String, (Browser, Search.Tab) -> Void)] = [
            ("its row", { $0.select($1) }),
            ("the tab before", { browser, _ in browser.step(-1) }),
            ("⌘1", { browser, _ in browser.select(index: 0) }),
            ("Previous Visited Tab", { browser, _ in browser.jumpTab(back: true) }),
            ("⌃Tab", { browser, _ in
                browser.switchTabs(backwards: false)
                browser.commitTabSwitch()
            }),
            ("New Tab", { browser, _ in browser.newTab() }),
            ("New Private Tab", { browser, _ in browser.newShyTab() }),
        ]
        for (name, leave) in ways {
            try withWindow { browser, home in
                let blank = browser.newTab()
                browser.typed = "unfinished"
                leave(browser, home)
                XCTAssertNotEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.typed, "", "\(name): the words stay behind")
                let asked = browser.focusRequest
                browser.select(blank)
                XCTAssertTrue(blank.isBlank, name)
                XCTAssertEqual(browser.typed, "unfinished", name)
                XCTAssertGreaterThan(browser.focusRequest, asked, "\(name): and the field takes the keys")
            }
        }
    }

    func testEachEmptyTabKeepsItsOwnWords() throws {
        try withWindow { browser, home in
            let first = browser.newTab()
            browser.typed = "first words"
            let second = browser.newTab()
            XCTAssertNotEqual(first.id, second.id)
            browser.typed = "second words"
            for _ in 0..<2 {
                browser.select(first)
                XCTAssertEqual(browser.typed, "first words")
                browser.select(second)
                XCTAssertEqual(browser.typed, "second words")
            }
            // Changed on the way back, the new words are the ones kept.
            browser.typed = "second thoughts"
            browser.select(home)
            XCTAssertEqual(browser.typed, "")
            browser.select(second)
            XCTAssertEqual(browser.typed, "second thoughts")
            browser.typed = ""
            browser.select(first)
            browser.select(second)
            XCTAssertEqual(browser.typed, "", "cleared words stay cleared")
        }
    }

    func testClosingTheTabInFrontLandsOnTheWaitingWords() throws {
        try withWindow { browser, _ in
            let blank = browser.newTab()
            browser.typed = "unfinished"
            let front = browser.open(next, foreground: false, atEnd: true)
            browser.select(front)
            browser.closeTab(front)
            XCTAssertEqual(browser.activeID, blank.id)
            XCTAssertEqual(browser.typed, "unfinished")
        }
    }

    /// ⌘K's words were for finding a tab.
    func testWordsGivenToTabSearchAreNotKept() throws {
        let ways: [(String, (Browser, Search.Tab) -> Void)] = [
            ("its row", { $0.select($1) }),
            ("New Private Tab", { browser, _ in browser.newShyTab() }),
        ]
        for (name, leave) in ways {
            try withWindow { browser, home in
                let blank = browser.newTab()
                browser.summon()
                browser.typed = "page"
                leave(browser, home)
                XCTAssertNotEqual(browser.activeID, blank.id, name)
                browser.select(blank)
                XCTAssertEqual(browser.typed, "", name)
            }
        }
    }

    /// Over a page, a tab picked in ⌘K leaves nothing for ⌘T or ⌘L.
    func testATabPickedOverAPageLeavesNoWords() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("Return", { $0.submit() }),
            ("click", { $0.take($0.offers[0]) }),
        ]
        for (name, pick) in ways {
            try withWindow(floating: true) { browser, _ in
                let other = browser.open(next, foreground: false)
                other.restore(url: next, title: "Other")
                browser.summon()
                browser.typed = "other"
                XCTAssertEqual(browser.offers.first?.tab, other.id, name)
                pick(browser)
                XCTAssertEqual(browser.activeID, other.id, name)
                XCTAssertEqual(browser.typed, "", name)
                browser.launch()
                XCTAssertTrue(browser.launching, name)
                XCTAssertEqual(browser.typed, "", name)
            }
        }
    }

    /// ⌘K's ways of picking a tab, each from an empty one.
    private let picks: [(String, (Browser) -> Void)] = [
        ("Return", { $0.submit() }),
        ("⌘Return", { $0.submit(aside: true) }),
        ("click", { $0.take($0.offers[0]) }),
        ("⌘ let go of", {
            $0.picked = nil
            $0.stepSummon()
            $0.landSummon()
        }),
    ]

    func testATabPickedFromAnEmptyTabLeavesItEmpty() throws {
        for (name, pick) in picks {
            try withWindow { browser, home in
                let blank = browser.newTab()
                browser.summon()
                browser.typed = "page"
                XCTAssertEqual(browser.offers.first?.tab, home.id, name)
                pick(browser)
                XCTAssertEqual(browser.activeID, home.id, name)
                XCTAssertEqual(browser.typed, "", name)
                XCTAssertFalse(browser.fieldShowing, name)
                XCTAssertTrue(blank.isBlank, name)
                XCTAssertTrue(browser.tabs.contains { $0 === blank }, name)
            }
        }
    }

    func testD05ATabPickedInTabSearchLeavesNoDraft() throws {
        for (name, pick) in picks {
            for older in ["", "older words"] {
                try withWindow { browser, home in
                    let blank = browser.newTab()
                    browser.typed = older
                    browser.select(home)
                    browser.select(blank)
                    browser.summon()
                    browser.typed = "page"
                    pick(browser)
                    XCTAssertEqual(browser.activeID, home.id, name)
                    XCTAssertEqual(blank.draft, "", "\(name), over: \(older)")
                    browser.select(blank)
                    XCTAssertEqual(browser.typed, "", "\(name), over: \(older)")
                    // What is typed there next is a draft again.
                    browser.typed = "unfinished"
                    browser.select(home)
                    browser.select(blank)
                    XCTAssertEqual(browser.typed, "unfinished", name)
                }
            }
        }
    }

    /// The last tab's placeholder has no row to go back by: with no words of
    /// its own to keep, it goes.
    func testD05ThePlaceholderDoesNotStayForWordsUsedInTabSearch() throws {
        try withPlaceholder { browser, pin, left in
            browser.summon()
            browser.typed = "page"
            XCTAssertEqual(browser.offers.first?.tab, pin.id)
            browser.submit()
            settle()
            XCTAssertEqual(browser.activeID, pin.id)
            XCTAssertFalse(browser.tabs.contains { $0 === left })
        }
    }

    /// ⌘K's words, whatever comes in front of the empty tab it was pressed on.
    func testTabSearchsWordsAreNotKeptWhateverOpens() throws {
        for (name, open) in opensInFront {
            try withWindow { browser, home in
                browser.prefs.usesTabGroups = true
                browser.addTabGroup(containing: home)
                browser.close(browser.open(next, foreground: false))
                let blank = browser.newTab()
                browser.summon()
                browser.typed = "page"
                open(browser)
                XCTAssertNotEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.typed, "", name)
                browser.select(blank)
                XCTAssertEqual(browser.typed, "", name)
            }
        }
    }

    /// ⇧⌘Return: the words went to the page they opened.
    func testWordsThatOpenedAPageAreNotKept() throws {
        try withWindow { browser, _ in
            let blank = browser.newTab()
            browser.typed = next.absoluteString
            browser.submit(aside: true, front: true)
            XCTAssertEqual(browser.active?.address, next)
            XCTAssertEqual(browser.typed, "")
            browser.select(blank)
            XCTAssertTrue(blank.isBlank)
            XCTAssertEqual(browser.typed, "")
        }
    }

    // MARK: - D02, words kept whatever comes in front

    func testD02WordsOutlastWhateverOpensInFront() throws {
        for (name, open) in opensInFront {
            try withWindow { browser, home in
                browser.prefs.usesTabGroups = true
                browser.addTabGroup(containing: home)
                browser.close(browser.open(next, foreground: false))
                let blank = browser.newTab()
                // Left once already: the newer words are the ones kept.
                browser.typed = "older"
                browser.select(home)
                browser.select(blank)
                browser.typed = "unfinished"
                open(browser)
                XCTAssertNotEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.typed, "", "\(name): no words left over it")
                XCTAssertTrue(blank.isBlank, name)
                browser.select(blank)
                XCTAssertEqual(browser.typed, "unfinished", name)
            }
        }
    }

    func testD02EachHalfOfAPairKeepsItsWords() throws {
        try withWindow { browser, home in
            let left = browser.newTab()
            browser.typed = "left words"
            browser.startSplit()
            let right = try XCTUnwrap(browser.active)
            XCTAssertNotEqual(right.id, left.id)
            XCTAssertEqual(browser.typed, "")
            browser.typed = "right words"
            for _ in 0..<2 {
                browser.focusPane(left)
                XCTAssertEqual(browser.typed, "left words")
                browser.focusPane(right)
                XCTAssertEqual(browser.typed, "right words")
            }
            browser.select(home)
            XCTAssertEqual(browser.typed, "")
        }
    }

    func testD02WordsOutlastAWindowOpenedByAPage() async throws {
        for (beside, searching) in [(false, false), (true, false), (false, true), (true, true)] {
            try await opening(beside: beside) { browser in
                if searching {
                    browser.summon()
                }
                browser.typed = "unfinished"
            } then: { browser, blank in
                let message = "beside: \(beside), in tab search: \(searching)"
                XCTAssertNotEqual(browser.activeID, blank.id, message)
                XCTAssertEqual(browser.typed, "", "\(message): no words left over it")
                browser.select(blank)
                XCTAssertEqual(browser.typed, searching ? "" : "unfinished", message)
            }
        }
    }

    func testD06TabSearchEndsWhenAPageOpensAWindow() async throws {
        for beside in [false, true] {
            try await opening(beside: beside) { browser in
                browser.summon()
            } then: { browser, _ in
                XCTAssertFalse(browser.summoning, "beside: \(beside)")
                XCTAssertTrue(browser.allowsTabSwitcher, "beside: \(beside)")
            }
        }
    }

    // MARK: - words waiting behind

    /// Whatever opens over another tab, the words waiting in this one stay.
    func testWaitingWordsOutlastWhateverOpensElsewhere() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("a page in front", { $0.open(self.next, foreground: true) }),
            ("a page behind", { $0.open(self.next, foreground: false) }),
            ("another app's link", { $0.arrive(self.next) }),
            ("a bookmark", { $0.openBookmark(self.next) }),
            ("a bookmark in a new tab", { $0.pickBookmark(self.next, inNewTab: true) }),
            ("a tile", { $0.openTile(self.next, behind: false) }),
            ("a page in the same tab", { $0.visit(self.next) }),
            ("a private page", { $0.openShy(self.next) }),
            ("a closed tab", { $0.reopen() }),
            ("New Tab", { $0.newTab() }),
            ("New Private Tab", { $0.newShyTab() }),
        ]
        for (name, open) in ways {
            try withWindow { browser, home in
                browser.close(browser.open(next, foreground: false))
                let blank = browser.newTab()
                browser.typed = "unfinished"
                browser.select(home)
                open(browser)
                XCTAssertNotEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.typed, "", name)
                XCTAssertTrue(browser.tabs.contains { $0 === blank }, name)
                XCTAssertTrue(blank.isBlank, name)
                browser.select(blank)
                XCTAssertEqual(browser.typed, "unfinished", name)
            }
        }
    }

    /// Where a page goes with an empty tab in front, by whether it has words.
    func testAnotherAppsLinkTakesOnlyATabWithoutWords() throws {
        for (words, searching) in [("", false), ("unfinished", false), ("page", true)] {
            try withWindow { browser, _ in
                let blank = browser.newTab()
                if searching {
                    browser.summon()
                }
                browser.typed = words
                let count = browser.tabs.count
                browser.arrive(next)
                XCTAssertEqual(browser.active?.address, next, words)
                XCTAssertEqual(blank.isBlank, !words.isEmpty, words)
                XCTAssertEqual(browser.tabs.count, count + (words.isEmpty ? 0 : 1), words)
            }
        }
    }

    func testABookmarkOrTileOpensInTheEmptyTabInFront() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("bookmark", { $0.openBookmark(self.next) }),
            ("tile", { $0.openTile(self.next, behind: false) }),
            ("visit", { $0.visit(self.next) }),
        ]
        for (name, open) in ways {
            try withWindow { browser, home in
                let blank = browser.newTab()
                let count = browser.tabs.count
                open(browser)
                XCTAssertEqual(blank.address, next, name)
                XCTAssertEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.tabs.count, count, name)
                XCTAssertEqual(home.address, page, name)
            }
        }
    }

    /// Over a page, only `visit` takes that page's place.
    func testABookmarkOrTileLeavesThePageInFront() throws {
        let ways: [(String, Bool, (Browser) -> Void)] = [
            ("bookmark", false, { $0.openBookmark(self.next) }),
            ("tile", false, { $0.openTile(self.next, behind: false) }),
            ("visit", true, { $0.visit(self.next) }),
        ]
        for (name, replaces, open) in ways {
            try withWindow { browser, home in
                open(browser)
                XCTAssertEqual(home.address, replaces ? next : page, name)
                XCTAssertEqual(browser.active?.address, next, name)
                XCTAssertEqual(browser.tabs.count, replaces ? 1 : 2, name)
            }
        }
    }

    func testATileOfAPinnedPageLeavesTheEmptyTab() throws {
        try withWindow { browser, home in
            browser.pin(home)
            let pin = try XCTUnwrap(browser.tabs.first { $0.pin != nil })
            let blank = browser.newTab()
            browser.openTile(page, behind: false)
            XCTAssertEqual(browser.activeID, pin.id)
            XCTAssertTrue(blank.isBlank)
            XCTAssertTrue(browser.tabs.contains { $0 === blank })
        }
    }

    /// The pin in front already: only the field over it goes.
    func testATileOfThePinInFrontPutsTheFieldAway() throws {
        try withWindow { browser, home in
            browser.pin(home)
            let pin = try XCTUnwrap(browser.tabs.first { $0.pin != nil })
            browser.select(pin)
            browser.edit()
            XCTAssertTrue(browser.editing)
            browser.typed = "otters"
            browser.openTile(page, behind: false)
            XCTAssertEqual(browser.activeID, pin.id)
            XCTAssertFalse(browser.editing)
            XCTAssertEqual(browser.typed, "")
        }
    }

    func testAPageOpenedBehindLeavesTheWordsInTheField() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("a link", { $0.open(self.next, foreground: false) }),
            ("a bookmark", { $0.pickBookmark(self.next, inNewTab: true) }),
        ]
        for (name, open) in ways {
            try withWindow { browser, _ in
                let blank = browser.newTab()
                browser.typed = "unfinished"
                open(browser)
                XCTAssertEqual(browser.activeID, blank.id, name)
                XCTAssertEqual(browser.typed, "unfinished", name)
                XCTAssertTrue(browser.fieldShowing, name)
            }
        }
    }

    func testAPageOpenedInFrontTakesNoWordsAlong() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("a page", { $0.open(self.next, foreground: true) }),
            ("another app's link", { $0.arrive(self.next) }),
            ("a private page", { $0.openShy(self.next) }),
            ("a closed tab", { $0.reopen() }),
        ]
        for (name, open) in ways {
            try withWindow { browser, _ in
                browser.close(browser.open(next, foreground: false))
                let blank = browser.newTab()
                browser.typed = "unfinished"
                open(browser)
                XCTAssertEqual(browser.active?.address, next, name)
                XCTAssertEqual(browser.typed, "", name)
                XCTAssertFalse(browser.fieldShowing, name)
                XCTAssertTrue(blank.isBlank, name)
                XCTAssertTrue(browser.tabs.contains { $0 === blank }, name)
            }
        }
    }

    /// ⌘L's or ⌘T's field, up over the page before it.
    func testAPageOpenedInFrontPutsTheFieldAway() throws {
        for raise in [{ (browser: Browser) in browser.edit() }, { $0.launch() }] {
            try withWindow(floating: true) { browser, home in
                raise(browser)
                browser.typed = "unfinished"
                XCTAssertTrue(browser.editing)
                browser.open(next, foreground: true)
                XCTAssertNotEqual(browser.activeID, home.id)
                XCTAssertFalse(browser.fieldShowing)
                XCTAssertFalse(browser.launching)
                XCTAssertEqual(browser.typed, "")
            }
        }
    }

    // MARK: - tabs used again, and closed

    func testATabHoldingWordsIsNotUsedAgain() throws {
        for shy in [false, true] {
            for behind in [false, true] {
                try withWindow { browser, home in
                    let make = { shy ? browser.newShyTab() : browser.newTab() }
                    let held = make()
                    browser.typed = "unfinished"
                    if behind {
                        browser.select(home)
                    }
                    let made = make()
                    let message = "private: \(shy), behind: \(behind)"
                    XCTAssertNotEqual(made.id, held.id, message)
                    XCTAssertEqual(made.shy, shy, message)
                    XCTAssertEqual(browser.typed, "", message)
                    // The one without words is, and the words still wait.
                    browser.select(home)
                    XCTAssertEqual(make().id, made.id, message)
                    browser.select(held)
                    XCTAssertEqual(browser.typed, "unfinished", message)
                }
            }
        }
    }

    /// ⌘N's window with New tabs are private: its empty tab makes way, never
    /// one with words, nor an empty one beside it.
    func testOnlyATabWithoutWordsMakesWayForAPrivateOne() throws {
        try withWindow { browser, home in
            let blank = browser.newTab()
            browser.close(home)
            browser.beginPrivate()
            XCTAssertFalse(browser.tabs.contains { $0 === blank })
        }
        for behind in [false, true] {
            try withWindow { browser, home in
                let held = browser.newTab()
                browser.typed = "unfinished"
                browser.close(home)
                let idle = behind ? browser.newTab() : nil
                browser.beginPrivate()
                XCTAssertEqual(browser.active?.shy, true)
                if let idle {
                    XCTAssertTrue(browser.tabs.contains { $0 === idle })
                }
                browser.select(held)
                XCTAssertEqual(browser.activeID, held.id, "behind: \(behind)")
                XCTAssertEqual(browser.typed, "unfinished", "behind: \(behind)")
            }
        }
    }

    /// ⌘T with New tabs are private: the words in front go along to the
    /// private tab, and words waiting behind stay where they are.
    func testAPrivateNewTabLosesNoWords() throws {
        try withWindow { browser, _ in
            browser.prefs.newTabsArePrivate = true
            let blank = browser.newTab()
            browser.typed = "unfinished"
            browser.launch()
            XCTAssertEqual(browser.active?.shy, true)
            XCTAssertEqual(browser.typed, "unfinished")
            XCTAssertFalse(browser.tabs.contains { $0 === blank }, "not two tabs with the same words")
        }
        try withWindow { browser, home in
            browser.prefs.newTabsArePrivate = true
            let blank = browser.newTab()
            browser.typed = "unfinished"
            browser.select(home)
            browser.launch()
            XCTAssertEqual(browser.active?.shy, true)
            XCTAssertEqual(browser.typed, "")
            browser.select(blank)
            XCTAssertEqual(browser.typed, "unfinished")
        }
    }

    /// ⇧⌘T after Clear takes away the empty tab Clear left, unless it has
    /// been typed in since.
    func testUndoingClearKeepsAnEmptyTabWithWords() throws {
        for words in ["", "unfinished"] {
            try withWindow { browser, _ in
                browser.clearTabs()
                let left = try XCTUnwrap(browser.active)
                XCTAssertTrue(left.isBlank)
                browser.typed = words
                browser.reopen()
                XCTAssertEqual(browser.active?.address, page)
                XCTAssertEqual(browser.tabs.contains { $0 === left }, !words.isEmpty, words)
                if !words.isEmpty {
                    browser.select(left)
                    XCTAssertEqual(browser.typed, words)
                }
            }
        }
    }

    // MARK: - the last tab's placeholder

    func testThePlaceholderWithWordsStaysWhateverTabIsNext() throws {
        let ways: [(String, (Browser, Search.Tab) -> Void)] = [
            ("the pin", { $0.select($1) }),
            ("New Tab", { browser, _ in browser.newTab() }),
            ("New Private Tab", { browser, _ in browser.newShyTab() }),
        ]
        for (name, leave) in ways {
            try withPlaceholder { browser, pin, left in
                browser.typed = "unfinished"
                leave(browser, pin)
                XCTAssertNotEqual(browser.activeID, left.id, name)
                settle()
                XCTAssertTrue(browser.tabs.contains { $0 === left }, name)
                browser.select(left)
                XCTAssertEqual(browser.typed, "unfinished", name)
            }
        }
    }

    /// Its row picked while ⌘K holds words: they are no draft, but the empty
    /// tab stays, as it does today.
    func testThePlaceholderStaysForWordsLeftInTabSearch() throws {
        try withPlaceholder { browser, pin, left in
            browser.summon()
            browser.typed = "page"
            browser.select(pin)
            settle()
            XCTAssertTrue(browser.tabs.contains { $0 === left })
            XCTAssertEqual(left.draft, "")
        }
    }

    /// Its removal waits a turn, by when it may be in front again.
    func testThePlaceholderGoneBackToAtOnceStays() throws {
        try withPlaceholder { browser, pin, left in
            browser.select(pin)
            browser.select(left)
            settle()
            XCTAssertEqual(browser.activeID, left.id)
            XCTAssertTrue(browser.tabs.contains { $0 === left })
        }
    }

    func testThePlaceholderTypedInBeforeItsRemovalStays() throws {
        try withPlaceholder { browser, pin, left in
            browser.select(pin)
            browser.select(left)
            browser.typed = "unfinished"
            browser.select(pin)
            settle()
            XCTAssertTrue(browser.tabs.contains { $0 === left })
            browser.select(left)
            XCTAssertEqual(browser.typed, "unfinished")
        }
    }

    func testThePlaceholderGoesOnceItsWordsAreCleared() throws {
        try withPlaceholder { browser, pin, left in
            browser.typed = "unfinished"
            browser.select(pin)
            browser.select(left)
            browser.typed = ""
            browser.select(pin)
            settle()
            XCTAssertFalse(browser.tabs.contains { $0 === left })
            XCTAssertEqual(browser.activeID, pin.id)
        }
    }

    /// Without tab groups. With them on the tab goes: see D08a in the plan.
    func testAPageOpenedOverThePlaceholdersWordsLeavesItsTab() throws {
        try withPlaceholder { browser, _, left in
            browser.typed = "unfinished"
            browser.open(next, foreground: true)
            settle()
            XCTAssertTrue(browser.tabs.contains { $0 === left })
            XCTAssertEqual(browser.looseRow.first?.id, left.id, "with a row to go back by")
        }
    }

    // MARK: - a pair

    func testAnEmptyHalfGetsItsOwnWordsBack() throws {
        try withWindow { browser, home in
            let other = browser.open(next, foreground: false, atEnd: true)
            browser.startSplit()
            let half = try XCTUnwrap(browser.active)
            XCTAssertTrue(half.isBlank)
            browser.typed = "unfinished"
            browser.select(other)
            browser.select(home)
            XCTAssertEqual(browser.typed, "")
            let asked = browser.focusRequest
            browser.focusPane(half)
            XCTAssertEqual(browser.activeID, half.id)
            XCTAssertEqual(browser.typed, "unfinished")
            XCTAssertGreaterThan(browser.focusRequest, asked)
            // Nothing of its words over the page beside it.
            browser.focusPane(home)
            XCTAssertEqual(browser.typed, "")
            XCTAssertFalse(browser.fieldShowing)
        }
    }

    func testTabSearchsWordsAreNotKeptInAnEmptyHalf() throws {
        try withWindow { browser, home in
            browser.startSplit()
            let half = try XCTUnwrap(browser.active)
            browser.summon()
            browser.typed = "page"
            browser.focusPane(home)
            browser.focusPane(half)
            XCTAssertEqual(browser.typed, "")
        }
    }

    func testAnEmptyHalfIsNeitherUsedAgainNorClosed() throws {
        try withWindow { browser, home in
            browser.startSplit()
            let half = try XCTUnwrap(browser.active)
            browser.focusPane(home)
            XCTAssertNotEqual(browser.newTab().id, half.id)
            browser.beginPrivate()
            XCTAssertTrue(browser.tabs.contains { $0 === half })
        }
        // Nor two of them, in a window with nothing else.
        try withWindow { browser, home in
            browser.newTab()
            browser.close(home)
            browser.startSplit()
            let halves = try XCTUnwrap(browser.activeSplit).tabs
            browser.beginPrivate()
            XCTAssertEqual(browser.tabs.filter { !$0.shy }.map(\.id), halves)
        }
    }

    // MARK: - a window opened by a page

    /// A page behind opens a window, in front: the empty tab is not used for
    /// it, and words waiting in a third tab stay.
    func testAWindowOpenedByAPageLeavesTheOtherTabs() async throws {
        let server = try LocalPageServer([
            "/page": .init(type: "text/html", body: "<!doctype html><title>page</title>page"),
            "/opened": .init(type: "text/html", body: "<!doctype html><title>opened</title>opened"),
        ])
        defer { server.stop() }
        for beside in [false, true] {
            let (browser, home, restore) = window()
            defer { restore() }
            browser.prefs.frontLinksBeside = beside
            try await load(server.url("/page"), in: home)
            let waiting = browser.newTab()
            browser.typed = "unfinished"
            let front = browser.newTab()
            XCTAssertNotEqual(front.id, waiting.id)
            home.popupGesture.record(origin: nil, kind: "click")
            _ = try await home.web.evaluateJavaScript("window.open('/opened'); true")
            XCTAssertEqual(browser.active?.address, server.url("/opened"), "beside: \(beside)")
            XCTAssertEqual(browser.active?.opener, home.id, "beside: \(beside)")
            XCTAssertFalse(browser.fieldShowing, "beside: \(beside)")
            XCTAssertTrue(front.isBlank, "beside: \(beside)")
            browser.select(waiting)
            XCTAssertEqual(browser.typed, "unfinished", "beside: \(beside)")
        }
    }

    // MARK: - the empty tab's page

    func testAnEmptyTabsPageIsMadeOnceAtTheFirstLetter() throws {
        try withWindow { browser, home in
            let blank = browser.newTab()
            XCTAssertNil(blank.built)
            browser.typed = ""
            XCTAssertNil(blank.built, "nothing typed")
            browser.typed = "u"
            let made = try XCTUnwrap(blank.built)
            browser.typed = "un"
            browser.select(home)
            browser.select(blank)
            XCTAssertTrue(blank.built === made)
            browser.openBookmark(next)
            XCTAssertTrue(blank.built === made, "and is the page the tab goes with")
        }
    }

    func testWordsElsewhereMakeNoPageForAnEmptyTab() throws {
        try withWindow { browser, home in
            let blank = browser.newTab()
            browser.select(home)
            browser.edit()
            browser.typed = "for this page"
            XCTAssertNil(blank.built)
        }
    }

    // MARK: - a window

    /// Every way a tab comes in front of an empty one through `open` and its
    /// like. New Tab in Group needs a group in the window.
    private var opensInFront: [(String, (Browser) -> Void)] {
        [
            ("a page", { $0.open(self.next, foreground: true) }),
            ("another app's link", { $0.arrive(self.next) }),
            ("a private page", { $0.openShy(self.next) }),
            ("a closed tab", { $0.reopen() }),
            ("New Tab in Group", { $0.newTab(inGroup: $0.tabGroups[0].id) }),
            ("Settings", { $0.tuning = true }),
        ]
    }

    private func withWindow(floating: Bool = false, _ body: (Browser, Search.Tab) throws -> Void) rethrows {
        let (browser, home, restore) = window(floating: floating)
        defer { restore() }
        try body(browser, home)
    }

    /// One page, at `page`, in front.
    private func window(floating: Bool = false) -> (Browser, Search.Tab, () -> Void) {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let looks = (prefs.floatingNewTab, prefs.splitView, prefs.usesTabGroups, prefs.frontLinksBeside)
        let kinds = (prefs.newTabsArePrivate, prefs.privateTabsInSeparateWindow, prefs.newTabEveryTime)
        let last = prefs.newTabAfterLast
        (prefs.floatingNewTab, prefs.splitView, prefs.usesTabGroups, prefs.frontLinksBeside) =
            (floating, true, false, false)
        (prefs.newTabsArePrivate, prefs.privateTabsInSeparateWindow, prefs.newTabEveryTime) = (false, false, false)
        prefs.newTabAfterLast = true
        let browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        let home = browser.leaveOnePage(at: page)
        return (browser, home, {
            for tab in browser.tabs where tab.pin != nil {
                browser.unpin(tab)
            }
            browser.closeLeavingNoSession()
            (prefs.floatingNewTab, prefs.splitView, prefs.usesTabGroups, prefs.frontLinksBeside) = looks
            (prefs.newTabsArePrivate, prefs.privateTabsInSeparateWindow, prefs.newTabEveryTime) = kinds
            prefs.newTabAfterLast = last
        })
    }

    /// An empty tab in front, made ready, as a page behind opens a window.
    private func opening(
        beside: Bool,
        _ ready: (Browser) -> Void,
        then: (Browser, Search.Tab) -> Void
    ) async throws {
        let server = try LocalPageServer([
            "/page": .init(type: "text/html", body: "<!doctype html><title>page</title>page"),
            "/opened": .init(type: "text/html", body: "<!doctype html><title>opened</title>opened"),
        ])
        defer { server.stop() }
        let (browser, home, restore) = window()
        defer { restore() }
        browser.prefs.frontLinksBeside = beside
        try await load(server.url("/page"), in: home)
        let blank = browser.newTab()
        ready(browser)
        home.popupGesture.record(origin: nil, kind: "click")
        _ = try await home.web.evaluateJavaScript("window.open('/opened'); true")
        XCTAssertEqual(browser.active?.address, server.url("/opened"), "beside: \(beside)")
        then(browser, blank)
    }

    /// The last page closed beside a pin, with the floating field on: the
    /// field in front is a tab with no row of its own.
    private func withPlaceholder(_ body: (Browser, Search.Tab, Search.Tab) throws -> Void) throws {
        try withWindow(floating: true) { browser, home in
            browser.pin(home)
            let pin = try XCTUnwrap(browser.tabs.first { $0.pin != nil })
            let last = browser.open(next, foreground: true)
            browser.closeTab(last)
            let left = try XCTUnwrap(browser.active)
            XCTAssertTrue(left.isFloatingPlaceholder)
            try body(browser, pin, left)
        }
    }

    /// The turn the placeholder's removal waits for.
    private func settle() {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }

    private func load(_ url: URL, in tab: Search.Tab) async throws {
        tab.go(to: url)
        for _ in 0..<400 {
            let state = try? await tab.web.evaluateJavaScript("location.pathname + document.readyState") as? String
            if !tab.loading, state == url.path + "complete" {
                return
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("\(url) did not load")
    }
}

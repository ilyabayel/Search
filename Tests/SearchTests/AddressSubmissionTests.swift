import AppKit
import XCTest
@testable import Search

/// Where Return, ⌘Return, ⇧⌘Return, ⇧Return and a clicked row go from the
/// address field, in each of its modes: which tab, whether it comes to the
/// front, which group it joins, and what is remembered of an address typed.
/// The keys and the pointer that ask for each are in AddressSubmissionKeysTests.
@MainActor
final class AddressSubmissionTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    // MARK: - an address typed

    /// ⌘L is for the page in front. ⌘Return leaves it alone, for a tab of
    /// its own in the page's group.
    func testFromThePageAddress() throws {
        try expect(.pageAddress, .plain, .here)
        try expect(.pageAddress, .command, .newTab(front: false, grouped: true))
        try expect(.pageAddress, .shiftCommand, .newTab(front: true, grouped: true))
        try expect(.pageAddress, .paste, .here)
    }

    /// ⌘T's floating field makes a tab in front whichever key is used, and
    /// never in the group of the page it was raised over.
    func testFromTheFloatingNewTab() throws {
        for way in [Way.plain, .command, .shiftCommand, .paste] {
            try expect(.newTab, way, .newTab(front: true, grouped: false))
        }
    }

    /// ⌘K over a page never changes that page.
    func testFromTabSearch() throws {
        try expect(.tabSearch, .plain, .newTab(front: true, grouped: false))
        try expect(.tabSearch, .command, .newTab(front: false, grouped: true))
        try expect(.tabSearch, .shiftCommand, .newTab(front: true, grouped: true))
        try expect(.tabSearch, .paste, .newTab(front: true, grouped: false))
    }

    /// An empty tab is there to be filled, by ⌘K's field too.
    func testFromAnEmptyTab() throws {
        for mode in [Mode.emptyTab, .tabSearchOnEmptyTab] {
            try expect(mode, .plain, .here)
            try expect(mode, .command, .newTab(front: false, grouped: false))
            try expect(mode, .shiftCommand, .newTab(front: true, grouped: false))
            try expect(mode, .paste, .here)
        }
    }

    // MARK: - ⇧Return's own engine

    func testShiftReturnSearchesItsEngineWhereReturnWouldGo() throws {
        for (mode, landing) in [
            (Mode.pageAddress, Landing.here),
            (.newTab, .newTab(front: true, grouped: false)),
            (.emptyTab, .here),
            (.tabSearchOnEmptyTab, .here),
        ] {
            let field = try RaisedField(mode)
            defer { field.close() }
            // An address is searched for as words, and a row picked is passed over.
            field.browser.typed = "fresh.example"
            field.browser.walk(1)
            XCTAssertTrue(field.browser.submitToShiftEngine())
            field.assertWent(landing, to: "http://127.0.0.1:9/shift?q=fresh.example", "\(mode)")
            XCTAssertNil(field.landed.typedAddress, "\(mode): a search, whatever was typed")
            XCTAssertNil(field.landed.httpsGuess, "\(mode)")
        }
    }

    func testShiftReturnPassesOverTheSiteInTheField() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.typed = ""
        field.browser.siteChip = RaisedField.site
        field.browser.typed = "otters"
        XCTAssertTrue(field.browser.submitToShiftEngine())
        field.assertWent(.here, to: "http://127.0.0.1:9/shift?q=otters")
        XCTAssertNil(field.browser.siteChip)
    }

    func testShiftReturnWithNoEngineIsLeftToReturn() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.prefs.shiftEngine = nil
        field.browser.typed = "otters"
        XCTAssertFalse(field.browser.submitToShiftEngine())
        field.assertStayed(typed: "otters")
    }

    func testShiftReturnWithNothingTypedIsRefused() throws {
        for mode in [Mode.pageAddress, .newTab] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = ""
            let refusals = field.browser.refusals
            XCTAssertTrue(field.browser.submitToShiftEngine(), "taken, so Return doesn't run too")
            XCTAssertEqual(field.browser.refusals, refusals + 1)
            field.assertStayed(typed: "")
        }
    }

    func testShiftReturnInTabSearchWithNothingTypedIsRefused() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.browser.typed = ""
        let refusals = field.browser.refusals
        XCTAssertTrue(field.browser.submitToShiftEngine(), "taken, so Return doesn't run too")
        XCTAssertEqual(field.browser.refusals, refusals + 1)
        field.assertStayed(typed: "")
        XCTAssertTrue(field.browser.summoning)
    }

    /// ⌘K over a page never changes that page, whichever Return it is, with
    /// the words typed there or brought from another key.
    func testD04ShiftReturnInTabSearchOpensATab() throws {
        for raisedBy in [Mode.tabSearch, .pageAddress, .newTab] {
            let field = try RaisedField(raisedBy)
            defer { field.close() }
            field.browser.typed = "fresh.example"
            if raisedBy != .tabSearch {
                field.browser.summon()
                XCTAssertEqual(field.browser.typed, "fresh.example")
            }
            XCTAssertTrue(field.browser.submitToShiftEngine())
            field.assertWent(
                .newTab(front: true, grouped: false),
                to: "http://127.0.0.1:9/shift?q=fresh.example",
                "\(raisedBy)"
            )
            XCTAssertNil(field.landed.typedAddress, "\(raisedBy): a search, whatever was typed")
            XCTAssertNil(field.landed.httpsGuess, "\(raisedBy)")
        }
    }

    /// Over a peek, neither it nor the page under it changes.
    func testD04ShiftReturnInTabSearchOverAPeekOpensATab() throws {
        for mode in [Mode.pageAddress, .tabSearch] {
            for shift in [false, true] {
                let (field, peek) = try peeking(mode)
                defer { field.close() }
                if mode == .pageAddress {
                    field.browser.summon()
                }
                let message = "\(mode), ⇧: \(shift)"
                field.browser.typed = "fresh.example"
                let before = Set(field.browser.tabs.map(\.id))
                if shift {
                    XCTAssertTrue(field.browser.submitToShiftEngine())
                } else {
                    field.browser.submit()
                }
                let made = field.browser.tabs.filter { !before.contains($0.id) }
                XCTAssertEqual(made.count, 1, message)
                XCTAssertEqual(field.browser.activeID, made.first?.id, message)
                XCTAssertNil(made.first?.groupID, message)
                XCTAssertEqual(field.home.address, RaisedField.page, message)
                XCTAssertEqual(peek.address, RaisedField.peeked, message)
                field.assertFieldGone(message)
            }
        }
    }

    // MARK: - a row of the list

    /// A clicked row goes where Return on it goes, in every mode.
    func testAPlaceClickedGoesWhereReturnTakesIt() throws {
        for (mode, landing) in [
            (Mode.pageAddress, Landing.here),
            (.newTab, .newTab(front: true, grouped: false)),
            (.emptyTab, .here),
        ] {
            for clicked in [true, false] {
                let field = try RaisedField(mode)
                defer { field.close() }
                field.browser.typed = "kettlebell"
                let row = try XCTUnwrap(field.browser.offers.firstIndex { $0.url == RaisedField.visited })
                if clicked {
                    field.browser.take(field.browser.offers[row])
                } else {
                    field.browser.picked = row
                    field.browser.submit()
                }
                field.assertWent(landing, to: RaisedField.visited.absoluteString, "\(mode), clicked: \(clicked)")
                XCTAssertNil(field.landed.typedAddress, "a row chosen isn't an address typed")
                XCTAssertNil(field.landed.httpsGuess)
            }
        }
    }

    /// The pointer answers for itself: not the row walked to, nor the ending.
    func testAClickPassesOverTheRowWalkedTo() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.typed = "kettlebell"
        let row = try XCTUnwrap(field.browser.offers.firstIndex { $0.url == RaisedField.visited })
        let walkedTo = try XCTUnwrap(field.browser.offers.indices.first { $0 != row })
        field.browser.picked = walkedTo
        field.browser.take(field.browser.offers[row])
        field.assertWent(.here, to: RaisedField.visited.absoluteString)
    }

    func testAPlaceClickedFillsTheEmptyHalf() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.startSplit()
        let blank = try XCTUnwrap(field.browser.active)
        field.browser.typed = "kettlebell"
        field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.url == RaisedField.visited }))
        XCTAssertEqual(blank.address, RaisedField.visited)
        XCTAssertEqual(field.browser.activeSplit?.tabs, [field.home.id, blank.id])
        XCTAssertEqual(field.home.address, RaisedField.page)
        field.assertFieldGone()
    }

    /// The list isn't worked out again as a tab closes. Its row still names a
    /// page, which a click opens again.
    func testARowWhoseTabHasClosedOpensItsPageAgain() throws {
        for words in ["", "other"] {
            let field = try RaisedField(.tabSearch)
            defer { field.close() }
            field.browser.typed = words
            let row = try XCTUnwrap(field.browser.offers.first { $0.tab == field.other.id })
            field.browser.close(field.other)
            field.browser.take(row)
            field.assertWent(.newTab(front: true, grouped: false), to: "http://127.0.0.1:9/other", "\"\(words)\"")
        }
    }

    /// Return with nothing typed puts ⌘K away instead.
    func testReturnOnARowWhoseTabHasClosedPutsTabSearchAway() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        XCTAssertEqual(field.browser.offers.first?.tab, field.other.id)
        field.browser.close(field.other)
        field.browser.submit()
        XCTAssertTrue(field.newTabs.isEmpty)
        field.assertFieldGone()
    }

    /// Words that opened something are used up: the next ⌘T starts empty.
    func testAClickAndShiftReturnLeaveNoNewTabDraft() throws {
        let ways: [(String, (Browser) throws -> Void)] = [
            ("⇧Return", { XCTAssertTrue($0.submitToShiftEngine()) }),
            ("click", { browser in
                browser.take(try XCTUnwrap(browser.offers.first { $0.url == RaisedField.visited }))
            }),
        ]
        for (name, go) in ways {
            let field = try RaisedField(.newTab)
            defer { field.close() }
            field.browser.typed = "kettlebell"
            try go(field.browser)
            field.assertFieldGone(name)
            field.browser.launch()
            XCTAssertEqual(field.browser.typed, "", name)
        }
    }

    /// ⌘K's last row, the words themselves, in a new tab by either hand.
    func testTabSearchsOwnWordsClickedOrReturned() throws {
        for (mode, landing) in [
            (Mode.tabSearch, Landing.newTab(front: true, grouped: false)),
            (.tabSearchOnEmptyTab, .here),
        ] {
            for clicked in [true, false] {
                let field = try RaisedField(mode)
                defer { field.close() }
                field.browser.typed = "red pandas"
                XCTAssertEqual(field.browser.offers.map(\.kind), [.search])
                if clicked {
                    field.browser.take(field.browser.offers[0])
                } else {
                    field.browser.submit()
                }
                field.assertWent(landing, to: "http://127.0.0.1:9/main?q=red%20pandas", "\(mode), clicked: \(clicked)")
            }
        }
    }

    /// An open tab picked in ⌘K is gone to, never opened again, ⌘ held or not.
    func testAnOpenTabPickedIsGoneTo() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("click", { $0.take($0.offers[0]) }),
            ("Return", { $0.submit() }),
            ("⌘Return", { $0.submit(aside: true) }),
            ("⇧⌘Return", { $0.submit(aside: true, front: true) }),
        ]
        for (name, go) in ways {
            for mode in [Mode.tabSearch, .tabSearchOnEmptyTab] {
                let field = try RaisedField(mode)
                defer { field.close() }
                field.browser.typed = "other"
                XCTAssertEqual(field.browser.offers.first?.tab, field.other.id)
                go(field.browser)
                XCTAssertEqual(field.browser.activeID, field.other.id, name)
                XCTAssertTrue(field.newTabs.isEmpty, name)
                XCTAssertEqual(field.home.address, RaisedField.page, name)
                field.assertFieldGone(name)
            }
        }
    }

    /// The empty half of a pair takes the open tab in for Return and a click
    /// (EmptyHalfOpenTabsTests). ⌘Return goes to that tab and leaves the pair.
    func testCommandReturnOnAnOpenTabLeavesTheEmptyHalf() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.startSplit()
        let blank = try XCTUnwrap(field.browser.active)
        XCTAssertTrue(blank.isBlank)
        field.browser.typed = "other"
        field.browser.picked = try XCTUnwrap(field.browser.offers.firstIndex { $0.tab == field.other.id })
        field.browser.submit(aside: true)
        XCTAssertEqual(field.browser.activeID, field.other.id)
        XCTAssertNil(field.browser.activeSplit)
        XCTAssertTrue(field.browser.tabs.contains { $0.id == blank.id })
    }

    /// Return brings the tab into the pair, and its field goes.
    func testReturnOnAnOpenTabFillsTheEmptyHalf() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.startSplit()
        let blank = try XCTUnwrap(field.browser.active)
        field.browser.typed = "other"
        field.browser.picked = try XCTUnwrap(field.browser.offers.firstIndex { $0.tab == field.other.id })
        field.browser.submit()
        XCTAssertEqual(field.browser.activeID, field.other.id)
        XCTAssertEqual(field.browser.activeSplit?.tabs, [field.home.id, field.other.id])
        XCTAssertFalse(field.browser.tabs.contains { $0.id == blank.id })
        field.assertFieldGone()
    }

    /// An address typed in the empty half of a pair fills that half.
    func testAnAddressFillsTheEmptyHalf() throws {
        for shift in [false, true] {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            field.browser.dismiss()
            field.browser.startSplit()
            let blank = try XCTUnwrap(field.browser.active)
            field.browser.typed = "fresh.example/story"
            if shift {
                field.browser.submitToShiftEngine()
            } else {
                field.browser.submit()
            }
            XCTAssertEqual(
                blank.address?.absoluteString,
                shift ? "http://127.0.0.1:9/shift?q=fresh.example%2Fstory" : "https://fresh.example/story"
            )
            XCTAssertEqual(field.browser.activeSplit?.tabs, [field.home.id, blank.id])
            XCTAssertEqual(field.home.address, RaisedField.page)
        }
    }

    // MARK: - New Tab in Group

    /// The field raised for a group puts its tab at that group's end.
    func testTheGroupTheFieldWasRaisedForGetsTheTab() throws {
        let ways: [(String, (RaisedField) throws -> Void)] = [
            ("Return", { $0.browser.submit() }),
            ("⌘Return", { $0.browser.submit(aside: true) }),
            ("⇧Return", { XCTAssertTrue($0.browser.submitToShiftEngine()) }),
            ("Paste and Go", { $0.browser.submit(address: RaisedField.visited) }),
            ("click", { $0.browser.take(try XCTUnwrap($0.browser.offers.first { $0.url == RaisedField.visited })) }),
        ]
        for (name, go) in ways {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            let browser = field.browser
            browser.dismiss()
            let group = browser.addTabGroup(containing: field.other)
            browser.select(field.home)
            browser.newTab(inGroup: group)
            XCTAssertTrue(browser.launching, name)
            browser.typed = "kettlebell"
            try go(field)
            let made = try XCTUnwrap(field.newTabs.first, name)
            XCTAssertEqual(field.newTabs.count, 1, name)
            XCTAssertEqual(browser.activeID, made.id, name)
            XCTAssertEqual(browser.tabs.filter { $0.groupID == group }.map(\.id), [field.other.id, made.id], name)
        }
    }

    /// Any other key for the field, or putting it away, forgets the group.
    func testTheGroupIsForgottenWithTheField() throws {
        let ways: [(String, (Browser) -> Void)] = [
            ("put away", { $0.dismiss()
                $0.launch() }),
            ("⌘K", { $0.summon() }),
        ]
        for (name, change) in ways {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            field.browser.dismiss()
            let group = field.browser.addTabGroup(containing: field.other)
            field.browser.select(field.home)
            field.browser.newTab(inGroup: group)
            change(field.browser)
            field.browser.typed = "fresh.example/story"
            field.browser.submit()
            let made = try XCTUnwrap(field.newTabs.first, name)
            XCTAssertNil(made.groupID, name)
        }
    }

    /// A tile and a feed's post open where ⌘T's own tab would.
    func testTheGroupTheFieldWasRaisedForGetsATileOrAPost() throws {
        let post = FeedItem(id: UUID(), title: "Post", link: RaisedField.fresh)
        let ways: [(String, (Browser) -> Void)] = [
            ("tile", { $0.openTile(RaisedField.fresh, behind: false) }),
            ("tile behind", { $0.openTile(RaisedField.fresh, behind: true) }),
            ("post", { $0.openFeedItem(post) }),
        ]
        for (name, go) in ways {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            let browser = field.browser
            browser.dismiss()
            let group = browser.addTabGroup(containing: field.other)
            browser.select(field.home)
            browser.newTab(inGroup: group)
            XCTAssertTrue(browser.launching, name)
            go(browser)
            let made = try XCTUnwrap(field.newTabs.first, name)
            XCTAssertEqual(browser.tabs.filter { $0.groupID == group }.map(\.id), [field.other.id, made.id], name)
        }
    }

    /// Without a field up for a group, neither joins the page's.
    func testAPostOverAGroupedPageJoinsNoGroup() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.openFeedItem(FeedItem(id: UUID(), title: "Post", link: RaisedField.fresh))
        XCTAssertNil(try XCTUnwrap(field.newTabs.first).groupID)
    }

    /// A pop-up's tabs go to a window with tabs, into the group its field is
    /// up for.
    func testAPopUpsPostGoesToTheGroupThatWindowsFieldIsUpFor() throws {
        let field = try RaisedField(.pageAddress)
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let popup = Browser(record: WindowRecord(space: field.browser.spaceID), websitePopup: true)
        let previous = Front.shared.browser
        defer {
            Front.shared.set(previous)
            popup.closeAll()
            field.browser.window = nil
            window.close()
            field.close()
        }
        field.browser.window = window
        Front.shared.set(field.browser)
        field.browser.dismiss()
        let group = field.browser.addTabGroup(containing: field.other)
        field.browser.select(field.home)
        field.browser.newTab(inGroup: group)
        XCTAssertTrue(field.browser.launching)
        popup.openFeedItem(FeedItem(id: UUID(), title: "Post", link: RaisedField.fresh))
        XCTAssertEqual(field.newTabs.map(\.groupID), [group])
    }

    // MARK: - over a peek

    /// ⌘L over a peek is for the peek, whether typed, picked or pasted.
    func testThePeeksFieldChangesThePeek() throws {
        let ways: [(String, String, (Browser) throws -> Void)] = [
            ("typed", "https://fresh.example/story", {
                $0.typed = "fresh.example/story"
                $0.submit()
            }),
            ("picked", RaisedField.visited.absoluteString, { browser in
                browser.typed = "kettlebell"
                browser.picked = try XCTUnwrap(browser.offers.firstIndex { $0.url == RaisedField.visited })
                browser.submit()
            }),
            ("pasted", RaisedField.visited.absoluteString, { $0.submit(address: RaisedField.visited) }),
        ]
        for (name, address, go) in ways {
            let (field, peek) = try peeking(.pageAddress)
            defer { field.close() }
            XCTAssertTrue(field.browser.editingPeek, name)
            try go(field.browser)
            XCTAssertEqual(peek.address?.absoluteString, address, name)
            XCTAssertEqual(field.home.address, RaisedField.page, name)
            XCTAssertNil(field.home.typedAddress, "\(name): the page under it wasn't sent anywhere")
            XCTAssertNil(field.home.httpsGuess, name)
            XCTAssertNil(peek.typedAddress, "\(name): as today, nothing is remembered for a peek either")
            XCTAssertNil(peek.httpsGuess, name)
            XCTAssertTrue(field.newTabs.isEmpty, name)
            XCTAssertTrue(field.browser.peekInFront, name)
            field.assertFieldGone(name)
        }
    }

    /// ⌘Return over a peek, and ⌘K, make a tab: neither page changes.
    func testANewTabOverAPeekLeavesBothPages() throws {
        let ways: [(String, Mode, Bool, (Browser) -> Void)] = [
            ("⌘L, ⌘Return", .pageAddress, false, { $0.submit(aside: true) }),
            ("⌘L, ⇧⌘Return", .pageAddress, true, { $0.submit(aside: true, front: true) }),
            ("⌘K, Return", .tabSearch, true, { $0.submit() }),
            ("⌘K, ⌘Return", .tabSearch, false, { $0.submit(aside: true) }),
            ("⌘K, click", .tabSearch, true, { $0.take($0.offers[0]) }),
            ("⌘K, Paste and Go", .tabSearch, true, { $0.submit(address: RaisedField.fresh) }),
        ]
        for (name, mode, front, go) in ways {
            let (field, peek) = try peeking(mode)
            defer { field.close() }
            field.browser.typed = "fresh.example/story"
            go(field.browser)
            let made = try XCTUnwrap(field.newTabs.first, name)
            XCTAssertEqual(field.newTabs.count, 1, name)
            XCTAssertEqual(made.address, RaisedField.fresh, name)
            XCTAssertEqual(field.browser.activeID, front ? made.id : field.home.id, name)
            XCTAssertEqual(peek.address, RaisedField.peeked, name)
            XCTAssertEqual(field.home.address, RaisedField.page, name)
        }
    }

    /// ⌘T over a peek makes its empty tab at once: the words go there.
    func testCommandTOverAPeekLeavesBothPages() throws {
        let (field, peek) = try peeking(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.launch()
        XCTAssertFalse(field.browser.launching)
        let made = try XCTUnwrap(field.newTabs.first)
        XCTAssertEqual(field.browser.activeID, made.id)
        field.browser.typed = "fresh.example/story"
        field.browser.submit()
        XCTAssertEqual(made.address, RaisedField.fresh)
        XCTAssertEqual(field.newTabs.count, 1)
        XCTAssertEqual(peek.address, RaisedField.peeked)
        XCTAssertEqual(field.home.address, RaisedField.page)
    }

    /// Commands, Search's own pages and open tabs picked over a peek change
    /// neither page, from its own field or tab search.
    func testOtherChoicesOverAPeekLeaveBothPages() throws {
        let ways: [(String, Mode, (RaisedField) throws -> Void)] = [
            ("a command clicked", .pageAddress, { field in
                field.browser.typed = "history"
                field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.kind == .command(.history) }))
            }),
            ("a command by Return", .pageAddress, { field in
                field.browser.typed = "history"
                field.browser.submit()
            }),
            ("an open tab clicked", .tabSearch, { field in
                field.browser.typed = "Other"
                field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.tab == field.other.id }))
            }),
            ("an open tab by Return", .tabSearch, { field in
                field.browser.typed = "Other"
                field.browser.picked = try XCTUnwrap(field.browser.offers.firstIndex { $0.tab == field.other.id })
                field.browser.submit()
            }),
        ]
        for (name, mode, choose) in ways {
            let (field, peek) = try peeking(mode)
            defer { field.close() }
            try choose(field)
            if mode == .tabSearch {
                XCTAssertEqual(field.browser.activeID, field.other.id, name)
            } else {
                XCTAssertEqual(field.browser.active?.page?.kind, .history, name)
            }
            XCTAssertEqual(peek.address, RaisedField.peeked, name)
            XCTAssertEqual(field.home.address, RaisedField.page, name)
            field.assertFieldGone(name)
        }
    }

    /// ⌘K over a peek is never the peek's field, even out of its own.
    func testShiftReturnInTabSearchLeavesThePeek() throws {
        for mode in [Mode.pageAddress, .tabSearch] {
            let (field, peek) = try peeking(mode)
            defer { field.close() }
            if mode == .pageAddress {
                field.browser.summon()
            }
            field.browser.typed = "otters"
            XCTAssertTrue(field.browser.submitToShiftEngine())
            XCTAssertEqual(peek.address, RaisedField.peeked, "\(mode)")
            field.assertFieldGone("\(mode)")
        }
    }

    /// A peek hidden behind another tab takes no words carried to ⌘L there.
    func testWordsCarriedOverAnotherTabLeaveTheHiddenPeek() throws {
        let stays = Shared.prefs.peekStays
        defer { Shared.prefs.peekStays = stays }
        Shared.prefs.peekStays = true
        let (field, peek) = try peeking(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        field.browser.select(field.other)
        XCTAssertFalse(field.browser.peekInFront)
        field.browser.summon()
        field.browser.typed = "fresh.example/story"
        field.browser.edit()
        field.browser.submit()
        XCTAssertEqual(field.other.address, RaisedField.fresh)
        XCTAssertEqual(peek.address, RaisedField.peeked)
        XCTAssertEqual(field.home.address, RaisedField.page)
    }

    /// ⌘L again puts the field away, and its words with it.
    func testCommandLAgainPutsCarriedWordsAwayOverAPeek() throws {
        let (field, peek) = try peeking(.tabSearch)
        defer { field.close() }
        field.browser.typed = "otters"
        field.browser.edit()
        XCTAssertEqual(field.browser.typed, "otters")
        field.browser.edit()
        field.assertFieldGone()
        XCTAssertTrue(field.browser.peekInFront)
        XCTAssertEqual(peek.address, RaisedField.peeked)
        XCTAssertEqual(field.home.address, RaisedField.page)
    }

    /// A clicked row changes the peek, as Return on it does.
    func testD03AClickedRowChangesThePeek() throws {
        let (field, peek) = try peeking(.pageAddress)
        defer { field.close() }
        field.browser.typed = "kettlebell"
        field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.url == RaisedField.visited }))
        assertOnlyThePeekWent(peek, to: RaisedField.visited.absoluteString, field)
    }

    func testD03ShiftReturnChangesThePeek() throws {
        let (field, peek) = try peeking(.pageAddress)
        defer { field.close() }
        field.browser.typed = "otters"
        XCTAssertTrue(field.browser.submitToShiftEngine())
        assertOnlyThePeekWent(peek, to: "http://127.0.0.1:9/shift?q=otters", field)
    }

    /// Words from ⌘K, or from a ⌘T field the peek came up under, are the
    /// peek's once ⌘L is pressed.
    func testD03WordsCarriedToThePeeksFieldChangeThePeek() throws {
        let ways: [(String, String, (Browser) throws -> Void)] = [
            ("Return", RaisedField.fresh.absoluteString, { $0.submit() }),
            ("⇧Return", "http://127.0.0.1:9/shift?q=fresh.example%2Fstory", { _ = $0.submitToShiftEngine() }),
            ("Paste and Go", RaisedField.visited.absoluteString, { $0.submit(address: RaisedField.visited) }),
            ("click", RaisedField.visited.absoluteString, { browser in
                browser.typed = "kettlebell"
                browser.take(try XCTUnwrap(browser.offers.first { $0.url == RaisedField.visited }))
            }),
        ]
        for (name, address, go) in ways {
            for fromNewTab in [false, true] {
                let field: RaisedField
                let peek: Search.Tab
                if fromNewTab {
                    field = try RaisedField(.newTab)
                    field.browser.typed = "fresh.example/story"
                    field.browser.peek(RaisedField.peeked, from: field.home)
                    peek = try XCTUnwrap(field.browser.peekTab)
                    XCTAssertTrue(field.browser.launching)
                } else {
                    (field, peek) = try peeking(.tabSearch)
                    field.browser.typed = "fresh.example/story"
                }
                defer { field.close() }
                field.browser.edit()
                XCTAssertEqual(field.browser.typed, "fresh.example/story", name)
                try go(field.browser)
                assertOnlyThePeekWent(peek, to: address, field, "\(name), from ⌘T: \(fromNewTab)")
            }
        }
    }

    /// ⌘K after ⌘L compares the words with the peek's address, not with
    /// that of the page under it.
    func testD03ThePagesAddressTypedOverAPeekIsCarriedBack() throws {
        let (field, _) = try peeking(.tabSearch)
        defer { field.close() }
        let words = Address.displayed(RaisedField.page)
        field.browser.typed = words
        field.browser.edit()
        field.browser.summon()
        XCTAssertEqual(field.browser.typed, words)
    }

    /// ⌘C over the peek's own address, typed in ⌘K, copies it whole.
    func testD03CopyInThePeeksFieldKnowsThePeek() throws {
        try XCTSkipUnless(InternationalDomain.canCheckDisplay)
        let (field, peek) = try peeking(.tabSearch)
        defer { field.close() }
        let url = try XCTUnwrap(URL(string: "https://xn--wgv71a119e.test:8443/a"))
        peek.restore(url: url, title: "Peek")
        let words = Address.displayed(url)
        XCTAssertNotEqual(words, url.absoluteString)
        field.browser.typed = words
        field.browser.edit()
        let whole = NSRange(location: 0, length: words.utf16.count)
        XCTAssertEqual(field.browser.copiedFieldAddress(words, selection: whole), url.absoluteString)
    }

    /// The peek's field goes with the peek, whatever words it was raised with:
    /// left up, it would send them to the page under it.
    func testD03TheFieldWithCarriedWordsGoesWithThePeek() throws {
        for close in [{ (browser: Browser) in browser.closePeek() }, { $0.dismissPeek() }] {
            let (field, _) = try peeking(.tabSearch)
            defer { field.close() }
            field.browser.typed = "otters"
            field.browser.edit()
            close(field.browser)
            field.assertFieldGone()
            XCTAssertEqual(field.home.address, RaisedField.page)
        }
    }

    // MARK: - where the tab goes, and whether it loads

    /// Over a page in no group, both kinds of tab come right after it.
    func testOutOfAGroupTheTabComesAfterThePage() throws {
        for (mode, way) in [(Mode.newTab, Way.plain), (.tabSearch, .plain), (.pageAddress, .command)] {
            let field = try RaisedField(mode, grouped: false)
            defer { field.close() }
            field.browser.typed = "fresh.example/story"
            field.go(way)
            let made = try XCTUnwrap(field.newTabs.first)
            XCTAssertEqual(field.browser.tabs.map(\.id), [field.home.id, made.id, field.other.id], "\(mode)")
        }
    }

    /// With Load background tabs when you go to them, ⌘Return's waits.
    /// One in front never does.
    func testATabBehindMayWaitToLoad() throws {
        for (way, waits) in [(Way.command, true), (.shiftCommand, false)] {
            let field = try RaisedField(.pageAddress)
            let lazy = field.browser.prefs.lazyTabs
            defer {
                field.browser.prefs.lazyTabs = lazy
                field.close()
            }
            field.browser.prefs.lazyTabs = true
            field.browser.typed = "fresh.example/story"
            field.go(way)
            XCTAssertEqual(field.newTabs.first?.asleep, waits, "\(way)")
        }
    }

    // MARK: - what is remembered of an address typed

    func testAnAddressTypedWithoutItsSchemeIsAGuess() throws {
        for (mode, way) in [
            (Mode.pageAddress, Way.plain),
            (.pageAddress, .command),
            (.pageAddress, .shiftCommand),
            (.newTab, .plain),
            (.newTab, .command),
            (.emptyTab, .plain),
        ] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = "fresh.example/story"
            field.go(way)
            let tab = field.landed
            XCTAssertEqual(tab.typedAddress?.url, RaisedField.fresh, "\(mode) \(way)")
            XCTAssertEqual(tab.httpsGuess, RaisedField.fresh, "\(mode) \(way): may fall back to http")
            XCTAssertFalse(retries(tab, RaisedField.fresh), "\(mode) \(way): a guess not found isn't tried again")
        }
    }

    func testAnAddressTypedWithItsSchemeIsNoGuess() throws {
        for (mode, way) in [
            (Mode.pageAddress, Way.plain),
            (.newTab, .plain),
            (.newTab, .command),
            (.emptyTab, .plain),
        ] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = RaisedField.fresh.absoluteString
            field.go(way)
            let tab = field.landed
            XCTAssertEqual(tab.typedAddress?.url, RaisedField.fresh, "\(mode) \(way)")
            XCTAssertNil(tab.httpsGuess, "\(mode) \(way)")
            XCTAssertTrue(retries(tab, RaisedField.fresh), "\(mode) \(way)")
        }
    }

    func testAPastedAddressIsTypedButNoGuess() throws {
        for mode in [Mode.pageAddress, .newTab, .tabSearch] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.submit(address: RaisedField.fresh)
            let tab = field.landed
            XCTAssertEqual(tab.typedAddress?.url, RaisedField.fresh, "\(mode)")
            XCTAssertNil(tab.httpsGuess, "\(mode)")
            XCTAssertTrue(retries(tab, RaisedField.fresh), "\(mode)")
        }
    }

    /// Finished from history, the address is one you have been to, even where
    /// what was typed was already an address.
    func testAnAddressFinishedInGreyIsTypedButNoGuess() throws {
        let known = try XCTUnwrap(URL(string: "https://finishable.example/story"))
        for typed in ["finisha", "finishable.example/st"] {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            field.browser.history.record(known, title: "Finishable")
            defer { field.browser.history.forget(History.identity(for: known)) }
            field.browser.typed = typed
            XCTAssertNotNil(field.browser.ending, typed)
            field.browser.submit()
            XCTAssertEqual(field.home.address?.host(), known.host(), typed)
            XCTAssertNotNil(field.home.typedAddress, typed)
            XCTAssertEqual(field.home.typedAddress?.url, field.home.address, typed)
            XCTAssertNil(field.home.httpsGuess, typed)
        }
    }

    /// Words searched for, and an address given to ⌘K as its picked row.
    func testNothingIsRememberedOfASearchOrOfTabSearch() throws {
        for (mode, words) in [
            (Mode.pageAddress, "red pandas"),
            (.newTab, "red pandas"),
            (.tabSearch, "fresh.example/story"),
        ] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = words
            field.browser.submit()
            let tab = field.landed
            XCTAssertNil(tab.typedAddress, "\(mode)")
            XCTAssertNil(tab.httpsGuess, "\(mode)")
        }
    }

    /// The tab goes elsewhere before the address typed in it has answered.
    func testAClickAndShiftReturnForgetTheAddressTypedBefore() throws {
        for clicked in [true, false] {
            let field = try RaisedField(.pageAddress)
            defer { field.close() }
            field.browser.typed = "fresh.example/story"
            field.browser.submit()
            XCTAssertEqual(field.home.httpsGuess, RaisedField.fresh)
            field.browser.edit()
            field.browser.typed = "kettlebell"
            if clicked {
                field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.url == RaisedField.visited }))
            } else {
                XCTAssertTrue(field.browser.submitToShiftEngine())
            }
            XCTAssertNil(field.home.typedAddress, "clicked: \(clicked)")
            XCTAssertNil(field.home.httpsGuess, "clicked: \(clicked)")
        }
    }

    func testAPrivateTabKeepsNoTypedAddress() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.dismiss()
        let tab = field.browser.newShyTab()
        field.browser.typed = "fresh.example/story"
        field.browser.submit()
        XCTAssertEqual(tab.address, RaisedField.fresh)
        XCTAssertNil(tab.typedAddress)
        XCTAssertEqual(tab.httpsGuess, RaisedField.fresh, "kept only until the page answers")
    }

    // MARK: - answers that open no page

    func testNothingTypedIsRefused() throws {
        for (mode, way) in [(Mode.pageAddress, Way.plain), (.pageAddress, .command), (.newTab, .command)] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = ""
            let refusals = field.browser.refusals
            field.go(way)
            XCTAssertEqual(field.browser.refusals, refusals + 1, "\(mode) \(way)")
            field.assertStayed(typed: "")
        }
    }

    /// ⌘T, Return: the row picked for it is an empty tab.
    func testReturnInAnEmptyFloatingFieldOpensAnEmptyTab() throws {
        for clicked in [true, false] {
            let field = try RaisedField(.newTab)
            defer { field.close() }
            if clicked {
                field.browser.take(field.browser.offers[0])
            } else {
                field.browser.submit()
            }
            XCTAssertEqual(field.newTabs.count, 1)
            XCTAssertEqual(field.browser.active?.isBlank, true)
            XCTAssertFalse(field.browser.launching)
        }
    }

    func testTabSearchWithNothingToPickIsPutAway() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.browser.close(field.other)
        field.browser.typed = ""
        XCTAssertTrue(field.browser.offers.isEmpty)
        let refusals = field.browser.refusals
        field.browser.submit()
        XCTAssertFalse(field.browser.editing)
        XCTAssertFalse(field.browser.summoning)
        XCTAssertEqual(field.browser.refusals, refusals)
        XCTAssertEqual(field.home.address, RaisedField.page)
    }

    /// Words with nowhere to go leave ⌘K as it was, so the next Return still
    /// spares the page. A line break is one: not empty, but nothing to search for.
    func testD17ReturnRefusedInTabSearchLeavesTheNextOneItsOwnTab() throws {
        for way in [Way.plain, .command, .shiftCommand] {
            let field = try RaisedField(.tabSearch)
            defer { field.close() }
            field.browser.typed = "\n"
            XCTAssertTrue(field.browser.offers.isEmpty, "\(way)")
            let refusals = field.browser.refusals
            field.go(way)
            XCTAssertEqual(field.browser.refusals, refusals + 1, "\(way)")
            field.assertStayed(typed: "\n")
            XCTAssertTrue(field.browser.summoning, "\(way)")

            field.browser.typed = "fresh.example/story"
            field.browser.submit()
            field.assertWent(.newTab(front: true, grouped: false), to: RaisedField.fresh.absoluteString, "\(way)")
        }
    }

    /// "history", or its address: Search's own page, in its own tab.
    func testACommandOrAnInternalPageLeavesThePage() throws {
        for (words, way) in [
            ("history", Way.plain),
            ("search://history", .plain),
            ("search://history", .command),
        ] {
            for mode in [Mode.pageAddress, .newTab] {
                let field = try RaisedField(mode)
                defer { field.close() }
                field.browser.typed = words
                field.go(way)
                XCTAssertEqual(field.browser.active?.page?.kind, .history, "\(mode) \(words) \(way)")
                XCTAssertEqual(field.newTabs.count, 1, "\(mode) \(words) \(way)")
                XCTAssertEqual(field.home.address, RaisedField.page, "\(mode) \(words) \(way)")
                XCTAssertFalse(field.browser.launching)
            }
        }
    }

    /// A command that opens nothing puts the field away by itself.
    func testACommandThatStaysOnThePagePutsTheFieldAway() throws {
        for mode in [Mode.pageAddress, .newTab] {
            let field = try RaisedField(mode)
            defer { field.close() }
            let sidebar = field.browser.prefs.sidebar
            defer { field.browser.prefs.sidebar = sidebar }
            field.browser.typed = "toggle sidebar"
            field.browser.submit()
            XCTAssertNotEqual(field.browser.prefs.sidebar, sidebar, "\(mode)")
            XCTAssertEqual(field.browser.activeID, field.home.id, "\(mode)")
            field.assertFieldGone("\(mode)")
        }
    }

    /// In ⌘K its address is a row, and a click on it goes where Return does:
    /// the page's own tab, not the empty one or the page in front.
    func testAnInternalPageClickedIsShownInItsOwnTab() throws {
        for mode in [Mode.tabSearch, .tabSearchOnEmptyTab] {
            for clicked in [true, false] {
                let message = "\(mode), clicked: \(clicked)"
                let field = try RaisedField(mode)
                defer { field.close() }
                let front = field.browser.activeID
                field.browser.typed = "search://history"
                if clicked {
                    field.browser.take(try XCTUnwrap(field.browser.offers.first))
                } else {
                    field.browser.submit()
                }
                XCTAssertEqual(field.browser.active?.page?.kind, .history, message)
                XCTAssertEqual(field.newTabs.map(\.id), [field.browser.activeID], message)
                XCTAssertTrue(field.browser.tabs.contains { $0.id == front && $0.page == nil }, message)
                field.assertFieldGone(message)
            }
        }
    }

    func testACommandClickedLeavesThePage() throws {
        for mode in [Mode.pageAddress, .newTab] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.browser.typed = "history"
            field.browser.take(try XCTUnwrap(field.browser.offers.first { $0.kind == .command(.history) }))
            XCTAssertEqual(field.browser.active?.page?.kind, .history, "\(mode)")
            XCTAssertEqual(field.home.address, RaisedField.page, "\(mode)")
            field.assertFieldGone("\(mode)")
        }
    }

    func testAnotherAppsLinkIsHandedOver() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        let handed = Browser.handedOff.count
        field.browser.typed = "vnc://127.0.0.1"
        try XCTSkipIf(Address.otherApp(from: field.browser.typed) == nil, "no app for vnc:// here")
        field.browser.submit()
        XCTAssertEqual(Array(Browser.handedOff.dropFirst(handed)), ["vnc: typed"])
        XCTAssertEqual(field.home.address, RaisedField.page)
        XCTAssertTrue(field.newTabs.isEmpty)
        field.assertFieldGone()
    }

    func testTheSiteInTheFieldGetsTheWords() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        field.browser.typed = ""
        field.browser.siteChip = RaisedField.site
        field.browser.typed = "otters"
        field.browser.submit()
        field.assertWent(.here, to: "http://127.0.0.1:9/site?q=otters")
        XCTAssertNil(field.browser.siteChip)
    }

    /// ⌘Return with a site in ⌘L or ⌘K, and ⇧⌘Return in any field: a tab in
    /// the page's group, as for an address.
    func testTheSiteInTheFieldGetsTheWordsInATabOfTheirOwn() throws {
        for (mode, way, front) in [
            (Mode.pageAddress, Way.command, false),
            (.pageAddress, .shiftCommand, true),
            (.tabSearch, .command, false),
            (.newTab, .shiftCommand, true),
        ] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.type("otters", in: RaisedField.site)
            field.go(way)
            field.assertWent(
                .newTab(front: front, grouped: true),
                to: "http://127.0.0.1:9/site?q=otters",
                "\(mode) \(way)"
            )
            XCTAssertNil(field.browser.siteChip, "\(mode) \(way)")
        }
    }

    func testASiteWithNothingTypedIsRefused() throws {
        for (mode, way) in [(Mode.pageAddress, Way.command), (.newTab, .plain), (.newTab, .command)] {
            let field = try RaisedField(mode)
            defer { field.close() }
            field.type("", in: RaisedField.site)
            let refusals = field.browser.refusals
            field.go(way)
            XCTAssertEqual(field.browser.refusals, refusals + 1, "\(mode) \(way)")
            XCTAssertEqual(field.browser.siteChip, RaisedField.site, "\(mode) \(way)")
            field.assertStayed(typed: "")
        }
    }

    /// ⌘Return in ⌘T goes to the front, in no group, with a site as without.
    func testD07CommandReturnWithASiteOpensInFrontInNoGroup() throws {
        let field = try RaisedField(.newTab)
        defer { field.close() }
        field.type("otters", in: RaisedField.site)
        field.go(.command)
        field.assertWent(.newTab(front: true, grouped: false), to: "http://127.0.0.1:9/site?q=otters")
        XCTAssertNil(field.browser.siteChip)
    }

    /// Searched for on the site, an address is no address typed, nor a guess.
    func testD07AnAddressAfterASiteIsSearchedForThere() throws {
        for typed in ["fresh.example", "https://fresh.example"] {
            let field = try RaisedField(.newTab)
            defer { field.close() }
            field.type(typed, in: RaisedField.site)
            let url = try XCTUnwrap(RaisedField.site.url(for: typed))
            field.go(.command)
            field.assertWent(.newTab(front: true, grouped: false), to: url.absoluteString, typed)
            XCTAssertNil(field.landed.typedAddress, typed)
            XCTAssertNil(field.landed.httpsGuess, typed)
            XCTAssertTrue(retries(field.landed, url), "\(typed): no guess")
        }
    }

    /// A row walked to is passed over, as without a site.
    func testD07CommandReturnWithASitePassesOverThePickedRow() throws {
        let field = try RaisedField(.newTab)
        defer { field.close() }
        // Its past searches are read from the history of its own host.
        let site = SearchSite(name: "Site", host: "127.0.0.1", template: RaisedField.site.template)
        let past = try XCTUnwrap(site.url(for: "otters at sea"))
        field.browser.history.record(past, title: "Otters at sea")
        defer { field.browser.history.forget(History.identity(for: past)) }
        field.type("otters", in: site)
        field.browser.picked = try XCTUnwrap(field.browser.offers.firstIndex { $0.url == past })
        field.go(.command)
        field.assertWent(.newTab(front: true, grouped: false), to: "http://127.0.0.1:9/site?q=otters")
    }

    func testD07TheGroupTheFieldWasRaisedForGetsTheSitesTab() throws {
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        let browser = field.browser
        browser.dismiss()
        let group = browser.addTabGroup(containing: field.other)
        browser.select(field.home)
        browser.newTab(inGroup: group)
        XCTAssertTrue(browser.launching)
        field.type("otters", in: RaisedField.site)
        field.go(.command)
        let made = try XCTUnwrap(field.newTabs.first)
        XCTAssertEqual(made.address?.absoluteString, "http://127.0.0.1:9/site?q=otters")
        XCTAssertEqual(browser.activeID, made.id)
        XCTAssertEqual(browser.tabs.filter { $0.groupID == group }.map(\.id), [field.other.id, made.id])
    }

    // MARK: - the other fields

    /// A site in the address field is for the words typed there, not for those
    /// given to the tab editor or the menu's Paste and Go.
    func testD16TheOtherFieldsPassOverTheSiteInTheField() throws {
        let clip = NSPasteboard.general.string(forType: .string)
        defer { copy(clip) }
        let ways: [(String, (RaisedField) -> Void)] = [
            ("the tab editor", { field in
                field.browser.beginTabEdit(field.home, card: false)
                field.browser.tabDraft = "otters"
                field.browser.commitTabEdit()
            }),
            ("the tab editor left", { field in
                field.browser.beginTabEdit(field.home, card: false)
                field.browser.tabDraft = "otters"
                field.browser.finishTabEdit()
            }),
            ("Paste and Go", { field in
                self.copy("otters")
                field.browser.pasteAndGo()
            }),
        ]
        for (name, go) in ways {
            for site in [nil, RaisedField.site] {
                let field = try RaisedField(.pageAddress)
                defer { field.close() }
                field.browser.siteChip = site
                go(field)
                XCTAssertEqual(
                    field.home.address?.absoluteString,
                    "http://127.0.0.1:9/main?q=otters",
                    "\(name), site: \(site != nil)"
                )
                XCTAssertTrue(field.newTabs.isEmpty, name)
            }
        }
    }

    /// The menu's Paste and Go sends the page there from under the field.
    func testPasteAndGoPutsTheFieldAway() throws {
        let clip = NSPasteboard.general.string(forType: .string)
        defer { copy(clip) }
        for mode in [Mode.pageAddress, .newTab, .tabSearch] {
            let field = try RaisedField(mode)
            defer { field.close() }
            copy(RaisedField.visited.absoluteString)
            field.browser.pasteAndGo()
            XCTAssertEqual(field.home.address, RaisedField.visited, "\(mode)")
            field.assertFieldGone("\(mode)")
        }
    }

    /// So does ⇧⌘V in a small window, for its own page.
    func testD16ASmallWindowPassesOverTheSiteInTheField() throws {
        let clip = NSPasteboard.general.string(forType: .string)
        defer { copy(clip) }
        let field = try RaisedField(.pageAddress)
        defer { field.close() }
        LittleWindow.show(RaisedField.visited, for: field.browser, front: false)
        let little = try XCTUnwrap(LittleWindow.all.last)
        defer { little.close() }
        for site in [nil, RaisedField.site] {
            field.browser.siteChip = site
            little.tab.restore(url: RaisedField.visited, title: "")
            copy("otters")
            little.run("tabs.pasteAndGo")
            XCTAssertEqual(little.tab.address?.absoluteString, "http://127.0.0.1:9/main?q=otters")
            XCTAssertEqual(field.home.address, RaisedField.page)
        }
    }

    private func copy(_ words: String?) {
        NSPasteboard.general.clearContents()
        if let words {
            NSPasteboard.general.setString(words, forType: .string)
        }
    }

    /// ⌘K's own row is the address field's, and Return there searches the site.
    func testTabSearchsOwnRowSearchesTheSiteInTheField() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.type("otters", in: RaisedField.site)
        XCTAssertEqual(field.browser.offers.map(\.url.absoluteString), ["http://127.0.0.1:9/site?q=otters"])
    }

    // MARK: - ⌘ let go of

    /// ⌘K pressed once and let go: the list stays, nothing is picked for you.
    func testLettingGoAfterOnePressPicksNothing() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.browser.landSummon()
        XCTAssertTrue(field.browser.summoning)
        XCTAssertTrue(field.browser.editing)
        XCTAssertEqual(field.browser.activeID, field.home.id)
    }

    func testLettingGoAfterAWalkGoesToThePageReached() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        let third = field.browser.newTab()
        third.restore(url: URL(string: "http://127.0.0.1:9/third")!, title: "Third")
        field.browser.select(field.home)
        field.browser.summon()
        let second = try XCTUnwrap(field.browser.offers[1].tab)
        field.browser.stepSummon()
        XCTAssertEqual(field.browser.activeID, field.home.id, "not before ⌘ is let go of")
        field.browser.landSummon()
        XCTAssertEqual(field.browser.activeID, second)
        field.assertFieldGone()

        // The walk is over: the next ⌘ let go of picks nothing.
        field.browser.summon()
        field.browser.landSummon()
        XCTAssertEqual(field.browser.activeID, second)
        XCTAssertTrue(field.browser.summoning)
    }

    func testAWalkOffTheListPicksNothing() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.browser.stepSummon()
        XCTAssertNil(field.browser.picked, "one page to offer: a step goes off the end")
        field.browser.landSummon()
        XCTAssertEqual(field.browser.activeID, field.home.id)
        XCTAssertTrue(field.browser.summoning)
    }

    func testAWalkPutAwayIsForgotten() throws {
        let field = try RaisedField(.tabSearch)
        defer { field.close() }
        field.browser.stepSummon()
        field.browser.dismiss()
        field.browser.summon()
        field.browser.landSummon()
        XCTAssertEqual(field.browser.activeID, field.home.id)
        XCTAssertTrue(field.browser.summoning)
    }

    // MARK: - the field

    private enum Mode {
        case pageAddress, newTab, tabSearch, emptyTab, tabSearchOnEmptyTab
    }

    private enum Way {
        case plain, command, shiftCommand, paste
    }

    /// `grouped`: in the group of the page the field was raised over.
    private enum Landing: Equatable {
        case here
        case newTab(front: Bool, grouped: Bool)
    }

    private func expect(
        _ mode: Mode,
        _ way: Way,
        _ landing: Landing,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let field = try RaisedField(mode)
        defer { field.close() }
        field.browser.typed = "fresh.example/story"
        field.go(way)
        field.assertWent(landing, to: RaisedField.fresh.absoluteString, "\(mode) \(way)", file: file, line: line)
    }

    private func peeking(_ mode: Mode) throws -> (RaisedField, Search.Tab) {
        let field = try RaisedField(.pageAddress)
        field.browser.dismiss()
        field.browser.peek(RaisedField.peeked, from: field.home)
        let peek = try XCTUnwrap(field.browser.peekTab)
        XCTAssertTrue(field.browser.peekInFront)
        if mode == .tabSearch {
            field.browser.summon()
        } else {
            field.browser.edit()
        }
        return (field, peek)
    }

    private func assertOnlyThePeekWent(
        _ peek: Search.Tab,
        to address: String,
        _ field: RaisedField,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(peek.address?.absoluteString, address, message, file: file, line: line)
        XCTAssertEqual(field.home.address, RaisedField.page, message, file: file, line: line)
        XCTAssertTrue(field.newTabs.isEmpty, message, file: file, line: line)
        XCTAssertTrue(field.browser.peekInFront, message, file: file, line: line)
        field.assertFieldGone(message, file: file, line: line)
    }

    /// Whether a lookup that fails now would be tried again by itself.
    private func retries(_ tab: Search.Tab, _ url: URL) -> Bool {
        tab.dnsRetry.going(to: url, method: "GET", form: false)
        defer { tab.dnsRetry.stop() }
        return tab.dnsRetry.failed(url) { _ in false } == DNSRetryPolicy.trying
    }

    /// A window with a grouped page in front and another page open, and the
    /// field raised over it. Nothing it goes to answers: port 9, or a name
    /// kept for examples.
    @MainActor
    private final class RaisedField {
        static let page = URL(string: "http://127.0.0.1:9/page")!
        static let peeked = URL(string: "http://127.0.0.1:9/peeked")!
        static let visited = URL(string: "http://127.0.0.1:9/visited")!
        static let fresh = URL(string: "https://fresh.example/story")!
        static let site = SearchSite(name: "Site", host: "site.example", template: "http://127.0.0.1:9/site?q=%s")

        let browser: Browser
        let home: Search.Tab
        let other: Search.Tab
        /// The tab in front as the field came up.
        private let here: Search.Tab
        private let group: UUID?
        private let before: Set<Search.Tab.ID>
        private let restore: () -> Void

        init(_ mode: Mode, grouped: Bool = true) throws {
            _ = NSApplication.shared
            let prefs = Shared.prefs
            let saved = (prefs.floatingNewTab, prefs.usesTabGroups, prefs.splitView, prefs.addressLine)
            let engines = (prefs.engine, prefs.customEngine, prefs.shiftEngine, prefs.shiftCustom)
            restore = {
                (prefs.floatingNewTab, prefs.usesTabGroups, prefs.splitView, prefs.addressLine) = saved
                (prefs.engine, prefs.customEngine, prefs.shiftEngine, prefs.shiftCustom) = engines
            }
            (prefs.floatingNewTab, prefs.usesTabGroups, prefs.splitView, prefs.addressLine) = (true, true, true, false)
            (prefs.engine, prefs.customEngine) = (.custom, "http://127.0.0.1:9/main?q=%s")
            (prefs.shiftEngine, prefs.shiftCustom) = (.custom, "http://127.0.0.1:9/shift?q=%s")

            browser = Browser(record: WindowRecord())
            browser.welcoming = false
            browser.newsShowing = false
            browser.history.record(Self.visited, title: "Kettlebell club")
            home = browser.leaveOnePage(at: Self.page)
            other = browser.newTab()
            other.restore(url: URL(string: "http://127.0.0.1:9/other")!, title: "Other")
            group = grouped ? browser.addTabGroup(containing: home) : nil
            browser.select(home)
            switch mode {
            case .pageAddress:
                browser.edit()
            case .newTab:
                browser.launch()
                XCTAssertTrue(browser.launching)
            case .tabSearch:
                browser.summon()
            case .emptyTab:
                browser.newTab()
            case .tabSearchOnEmptyTab:
                browser.newTab()
                browser.summon()
            }
            here = try XCTUnwrap(browser.active)
            before = Set(browser.tabs.map(\.id))
            XCTAssertTrue(browser.fieldShowing)
        }

        func close() {
            browser.history.forget(History.identity(for: Self.visited))
            browser.closeLeavingNoSession()
            restore()
        }

        var newTabs: [Search.Tab] {
            browser.tabs.filter { !before.contains($0.id) }
        }

        /// The tab the field sent somewhere.
        var landed: Search.Tab {
            newTabs.first ?? here
        }

        /// Words typed after a site locked in the field.
        func type(_ words: String, in site: SearchSite) {
            browser.typed = ""
            browser.siteChip = site
            browser.typed = words
        }

        func go(_ way: Way) {
            switch way {
            case .plain:
                browser.submit()
            case .command:
                browser.submit(aside: true)
            case .shiftCommand:
                browser.submit(aside: true, front: true)
            case .paste:
                browser.submit(address: Self.fresh)
            }
        }

        func assertWent(
            _ landing: Landing,
            to address: String,
            _ message: String = "",
            file: StaticString = #filePath,
            line: UInt = #line
        ) {
            let startedAt = here === home ? Self.page : nil
            switch landing {
            case .here:
                XCTAssertTrue(newTabs.isEmpty, message, file: file, line: line)
                XCTAssertEqual(here.address?.absoluteString, address, message, file: file, line: line)
                XCTAssertEqual(browser.activeID, here.id, message, file: file, line: line)
            case .newTab(let front, let grouped):
                XCTAssertEqual(newTabs.map { $0.address?.absoluteString }, [address], message, file: file, line: line)
                XCTAssertEqual(here.address, startedAt, message, file: file, line: line)
                XCTAssertEqual(
                    browser.activeID,
                    front ? newTabs.first?.id : here.id,
                    message,
                    file: file,
                    line: line
                )
                XCTAssertEqual(newTabs.first?.groupID, grouped ? group : nil, message, file: file, line: line)
                // In the group, right after its page. Out of it, at the end.
                XCTAssertEqual(
                    browser.tabs.firstIndex { $0.id == newTabs.first?.id },
                    grouped ? 1 : browser.tabs.count - 1,
                    message,
                    file: file,
                    line: line
                )
            }
            assertFieldGone(message, file: file, line: line)
        }

        func assertFieldGone(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertFalse(browser.editing, message, file: file, line: line)
            XCTAssertFalse(browser.launching, message, file: file, line: line)
            XCTAssertFalse(browser.summoning, message, file: file, line: line)
            XCTAssertEqual(browser.typed, "", message, file: file, line: line)
        }

        /// The field still up, with nothing opened or changed.
        func assertStayed(typed: String, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(browser.editing, file: file, line: line)
            XCTAssertEqual(browser.typed, typed, file: file, line: line)
            XCTAssertTrue(newTabs.isEmpty, file: file, line: line)
            XCTAssertEqual(home.address, Self.page, file: file, line: line)
        }
    }
}

/// A window in the tests' shared world opens on the session file an earlier
/// test's window wrote, and leaves its own behind.
extension Browser {
    /// One tab, at `page`, whatever the window opened on.
    func leaveOnePage(at page: URL) -> Search.Tab {
        let home = newTab()
        for left in tabs where left.id != home.id {
            close(left)
        }
        home.restore(url: page, title: "Page")
        return home
    }

    func closeLeavingNoSession() {
        tabs.forEach { close($0) }
        writeSession(now: true)
        closeAll()
    }
}

import AppKit
import Combine
import XCTest
@testable import Search

/// The address field as what is under it changes: raised, changed from one
/// key to another and put away, over a page, an empty tab, an empty half of a
/// split and a peek. No window is drawn.
@MainActor
final class AddressPlacesTests: AddressFieldCase {
    private var made: AddressFieldWindow?

    private var field: AddressFieldWindow {
        guard let made else {
            preconditionFailure("read outside a test")
        }
        return made
    }

    private var browser: Browser {
        field.browser
    }

    override func setUp() async throws {
        try await super.setUp()
        made = try await window(drawn: false)
    }

    override func tearDown() async throws {
        made = nil
        try await super.tearDown()
    }

    // MARK: - raising a mode

    /// Each key asks for its own rows, worked out after the mode is set, and
    /// for the keys once.
    func testEachKeyRaisesTheFieldWithItsOwnRows() {
        let other = field.addPage("other")

        var asked = browser.focusRequest
        browser.launch()
        XCTAssertEqual(browser.fieldMode, .newTab)
        XCTAssertEqual(browser.typed, "")
        XCTAssertEqual(browser.offers.map(\.kind), [.command(.openBlankTab)])
        XCTAssertTrue(browser.blankTabPickedByDefault)
        XCTAssertEqual(browser.focusRequest, asked + 1)
        browser.dismiss()

        asked = browser.focusRequest
        browser.summon()
        XCTAssertEqual(browser.fieldMode, .switcher)
        XCTAssertEqual(browser.offers.map(\.tab), [other.id])
        XCTAssertEqual(browser.picked, 0)
        XCTAssertFalse(browser.cycling)
        XCTAssertEqual(browser.focusRequest, asked + 1)
        browser.dismiss()

        asked = browser.focusRequest
        browser.edit()
        XCTAssertEqual(browser.fieldMode, .thisTab)
        XCTAssertEqual(browser.typed, "http://127.0.0.1:9/home")
        XCTAssertFalse(browser.offers.contains { $0.tab == other.id })
        XCTAssertNil(browser.picked)
        XCTAssertEqual(browser.focusRequest, asked + 1)
    }

    /// Words typed go along from key to key, with the rows of the key pressed
    /// last. The page's own address, which nobody typed, doesn't.
    func testWordsGoFromKeyToKeyWithTheRowsOfTheLast() {
        let other = field.addPage("other")
        browser.launch()
        browser.typed = "other"
        XCTAssertFalse(browser.offers.contains { $0.tab == other.id })

        browser.summon()
        XCTAssertEqual(browser.typed, "other")
        XCTAssertEqual(browser.fieldMode, .switcher)
        XCTAssertFalse(browser.launching)
        XCTAssertEqual(browser.offers.first?.tab, other.id)
        XCTAssertEqual(browser.picked, 0)

        browser.edit()
        XCTAssertEqual(browser.typed, "other")
        XCTAssertEqual(browser.fieldMode, .thisTab)
        XCTAssertFalse(browser.offers.contains { $0.tab == other.id })
        XCTAssertNil(browser.picked)

        browser.launch()
        XCTAssertEqual(browser.typed, "other")
        XCTAssertEqual(browser.fieldMode, .newTab)
        browser.typed = ""
        browser.dismiss()

        browser.edit()
        browser.launch()
        XCTAssertEqual(browser.typed, "", "the page's address stays the page's")
        browser.dismiss()
        browser.edit()
        browser.summon()
        XCTAssertEqual(browser.typed, "")
    }

    /// Each key over each other one: the last pressed decides, alone.
    func testTheLastKeyPressedDecides() {
        let keys: [(mode: Browser.FieldMode, raise: (Browser) -> Void)] = [
            (.newTab, { $0.launch() }),
            (.thisTab, { $0.edit() }),
            (.switcher, { $0.summon() }),
        ]
        for first in keys {
            for next in keys where next.mode != first.mode {
                first.raise(browser)
                browser.typed = "otters"
                next.raise(browser)
                XCTAssertEqual(browser.fieldMode, next.mode, "after \(first.mode)")
                XCTAssertEqual(browser.launching, next.mode == .newTab, "after \(first.mode)")
                XCTAssertEqual(browser.summoning, next.mode == .switcher, "after \(first.mode)")
                XCTAssertEqual(browser.typed, "otters", "after \(first.mode)")
                browser.typed = ""
                browser.dismiss()
                field.assertClosed()
            }
        }
    }

    /// ⌘L edits in the address bar while it is in sight. The other two come up
    /// over the page, from there too.
    func testOnlyThePageAddressIsEditedInTheBar() {
        browser.prefs.addressLine = true
        browser.prefs.floatingAddressOnCommand = false
        browser.folded = false
        XCTAssertTrue(browser.addressLineInSight)
        for raise in [{ (b: Browser) in b.launch() }, { $0.summon() }] {
            browser.edit()
            XCTAssertTrue(browser.editingInline)
            raise(browser)
            XCTAssertTrue(browser.editing)
            XCTAssertFalse(browser.editingInline)
            browser.dismiss()
            field.assertClosed()
        }
    }

    /// ⌘T with the site of ⌘L's field in it starts without the site.
    func testANewTabFieldStartsWithoutTheSite() {
        browser.edit()
        browser.typed = ""
        browser.siteChip = AddressFieldWindow.site
        browser.typed = "otters"
        browser.launch()
        XCTAssertNil(browser.siteChip)
        XCTAssertEqual(browser.typed, "otters")
        XCTAssertEqual(browser.fieldMode, .newTab)
    }

    /// The site already in the field, put there again, leaves the row walked to.
    func testTheSameSiteLeavesTheRowPicked() {
        browser.edit()
        browser.typed = ""
        browser.siteChip = AddressFieldWindow.site
        browser.typed = "otters"
        browser.walk(1)
        XCTAssertEqual(browser.picked, 0)
        browser.siteChip = AddressFieldWindow.site
        XCTAssertEqual(browser.picked, 0)
    }

    /// Arc-style popup: the open tab typing picks is Return's, and the field
    /// keeps the words until the tab's row is walked to.
    func testATabPickedByTypingLeavesTheWordsInTheField() {
        browser.prefs.arcTabPopup = true
        let other = field.addPage("kettle")
        browser.launch()
        browser.typed = "kett"
        XCTAssertEqual(browser.offers.first?.tab, other.id)
        XCTAssertEqual(browser.picked, 0)
        XCTAssertEqual(browser.completed, "kett")
        browser.picked = 0
        XCTAssertEqual(browser.completed, "Kettle")
    }

    /// What draws the field hears of it coming up and going, or it would draw
    /// neither.
    func testTheWindowIsToldOfEachChangeOfMode() {
        let watch = ModeWatch(browser)
        for mode in [AddressMode.pageAddress(), .newTab(), .tabSearch(), .pageAddress()] {
            watch.heard = []
            browser.openField(mode, typed: "")
            XCTAssertEqual(watch.heard.count, 1, "\(mode)")
        }
        watch.heard = []
        browser.closeField()
        XCTAssertEqual(watch.heard.count, 1)
    }

    /// The tab in front picked in the row ends ⌘K, and the field stays, for
    /// that page now.
    func testPickingTheTabInFrontTurnsTabSearchIntoThePageAddress() {
        browser.summon()
        browser.typed = "otters"
        browser.select(field.home)
        XCTAssertEqual(browser.fieldMode, .thisTab)
        XCTAssertEqual(browser.typed, "otters")
    }

    // MARK: - walking ⌘K's list

    /// The window is drawn again only for what it shows: ⌘ held, let go of or
    /// a step down the list is the list's alone.
    func testAWalkDownTheListLeavesTheWindowAlone() {
        field.addPage("other")
        field.addPage("third")
        browser.summon()
        var drawn = 0
        let watch = browser.objectWillChange.sink { drawn += 1 }
        defer { watch.cancel() }
        let mode = ModeWatch(browser)
        browser.landSummon()
        browser.stepSummon()
        browser.stepSummon()
        XCTAssertTrue(browser.cycling)
        XCTAssertEqual(drawn, 0)
        XCTAssertEqual(mode.heard, [])
    }

    /// ⌘ is let go of after every shortcut there is, mostly with no ⌘K up.
    func testLettingGoOfCommandElsewhereLeavesTheWindowAlone() {
        for raise in [{ (_: Browser) in }, { $0.edit() }, { $0.launch() }] {
            raise(browser)
            var drawn = 0
            let watch = browser.objectWillChange.sink { drawn += 1 }
            defer { watch.cancel() }
            let mode = ModeWatch(browser)
            browser.landSummon()
            XCTAssertEqual(drawn, 0, "\(browser.fieldMode)")
            XCTAssertEqual(mode.heard, [], "\(browser.fieldMode)")
        }
    }

    /// The walk is ⌘K's. Another key pressed with ⌘ still down ends it, and
    /// letting go of ⌘ then takes nothing.
    func testAWalkEndsWithTheKeyThatReplacesIt() {
        field.addPage("other")
        for (name, raise) in [("⌘T", { (b: Browser) in b.launch() }), ("⌘L", { $0.edit() })] {
            let tabs = browser.tabs.map(\.id)
            browser.summon()
            browser.stepSummon()
            raise(browser)
            XCTAssertFalse(browser.cycling, name)
            browser.landSummon()
            XCTAssertEqual(browser.tabs.map(\.id), tabs, name)
            XCTAssertTrue(browser.editing, name)
            XCTAssertFalse(browser.summoning, name)
            browser.typed = ""
            browser.dismiss()
            browser.select(field.home)
        }
    }

    /// ⌘K out of a peek's field is no longer the peek's.
    func testD15TabSearchRaisedFromAPeeksFieldOutlastsThePeek() {
        browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        browser.edit()
        browser.summon()
        browser.typed = "otters"
        XCTAssertFalse(browser.editingPeek)
        browser.closePeek()
        XCTAssertEqual(browser.fieldMode, .switcher)
        XCTAssertEqual(browser.typed, "otters")
    }

    /// With a site in the field, any way of closing it takes the site too and
    /// leaves no row of what was up.
    func testClosingTakesTheSiteFromEveryKey() {
        field.addPage("other")
        for (name, raise) in [("⌘T", { (b: Browser) in b.launch() }), ("⌘L", { $0.edit() }), ("⌘K", { $0.summon() })] {
            for empty in [false, true] where !(empty && name == "⌘T") {
                browser.select(field.home)
                if empty {
                    browser.newTab()
                }
                raise(browser)
                browser.typed = ""
                browser.siteChip = AddressFieldWindow.site
                browser.typed = "otters"
                browser.open(AddressFieldWindow.page("front"), foreground: true)
                field.assertClosed("\(name), over an empty tab: \(empty)")
                XCTAssertEqual(browser.offers, [], name)
                XCTAssertNil(browser.launchGroup, name)
            }
        }
    }

    /// An empty tab given an extension's page in its place: the field that was
    /// up over it doesn't stay over the page.
    func testAReplacedNewTabKeepsNoField() {
        let blank = browser.newTab()
        browser.edit()
        XCTAssertTrue(browser.editing)
        browser.replaceNewTab(blank, with: AddressFieldWindow.page("instead"))
        XCTAssertNotEqual(browser.activeID, blank.id)
        XCTAssertEqual(browser.active?.isBlank, false)
        XCTAssertFalse(browser.fieldShowing)
        field.assertClosed()
    }

    // MARK: - putting it away

    /// Put away over a page, the field goes at once: it is no other key's on the way, which
    /// the window would hear of and act on.
    func testPuttingTheFieldAwayGoesThroughNoOtherMode() {
        let keys: [(name: String, press: (Browser) -> Void)] = [
            ("⌘T", { $0.launch() }),
            ("⌘L", { $0.edit() }),
            ("⌘K", { $0.searchTabsKey() }),
        ]
        for key in keys {
            let ways: [(name: String, press: (Browser) -> Void)] = [
                ("the same key", key.press),
                ("Escape", { $0.dismiss() }),
                ("⌘W", { $0.closeFront() }),
            ]
            for way in ways {
                key.press(browser)
                let raised = browser.addressMode
                let watch = ModeWatch(browser)
                way.press(browser)
                let heard = watch.heard
                field.assertClosed("\(key.name), \(way.name)")
                XCTAssertEqual(heard.first, raised, "\(key.name), \(way.name)")
                XCTAssertEqual(heard.filter { $0 != raised && $0 != .closed }, [], "\(key.name), \(way.name)")
            }
        }
    }

    /// ⌘T without the floating field, and ⇧⌘N: a new tab, or an empty one used
    /// again, shows its own field and none of the key's before it.
    func testANewTabPutsTheFieldAway() {
        for (name, raise) in [("⌘T", { (b: Browser) in b.launch() }), ("⌘L", { $0.edit() }), ("⌘K", { $0.summon() })] {
            for (kind, open) in [("regular", { (b: Browser) in b.newTab() }), ("private", { $0.newShyTab() })] {
                let row = browser.tabs.count
                for used in ["made", "used again"] {
                    browser.select(field.home)
                    raise(browser)
                    browser.typed = "otters"
                    let blank = open(browser)
                    XCTAssertEqual(browser.activeID, blank.id)
                    XCTAssertEqual(browser.tabs.count, row + 1, "\(name), \(kind), \(used)")
                    XCTAssertEqual(browser.fieldMode, .blank)
                    field.assertClosed("\(name), \(kind), \(used)")
                }
                if let blank = browser.active {
                    browser.close(blank)
                }
            }
        }
    }

    /// The same for a tab made in a group, without the floating field.
    func testANewTabInAGroupPutsTheFieldAway() {
        let group = browser.addTabGroup(containing: field.home)
        for (name, raise) in [("⌘T", { (b: Browser) in b.launch() }), ("⌘L", { $0.edit() }), ("⌘K", { $0.summon() })] {
            browser.select(field.home)
            raise(browser)
            browser.typed = "otters"
            browser.newTab(inGroup: group, allowFloating: false)
            XCTAssertEqual(browser.active?.groupID, group, name)
            XCTAssertEqual(browser.fieldMode, .blank, name)
            field.assertClosed(name)
        }
    }

    /// ⌘W on the only tab, an empty one the window keeps: ⌘L's or ⌘K's field
    /// goes, and the tab's own comes back empty and asks for the keys.
    func testCommandWOnTheLastEmptyTabLeavesItsOwnField() {
        browser.prefs.keepWindowAfterLast = true
        let blank = browser.newTab()
        browser.close(field.home)
        for (name, raise) in [("⌘L", { (b: Browser) in b.edit() }), ("⌘K", { $0.summon() })] {
            raise(browser)
            browser.typed = "otters"
            let asked = browser.focusRequest
            browser.closeFront()
            XCTAssertEqual(browser.tabs.map(\.id), [blank.id], name)
            XCTAssertEqual(browser.fieldMode, .blank, name)
            XCTAssertEqual(blank.draft, "", name)
            XCTAssertEqual(browser.focusRequest, asked + 1, name)
            field.assertClosed(name)
        }
    }

    /// One step each time: the site, then the field.
    func testDismissTakesTheSiteThenTheField() {
        browser.edit()
        browser.siteChip = AddressFieldWindow.site
        browser.typed = "otters"
        browser.dismiss()
        XCTAssertNil(browser.siteChip)
        XCTAssertTrue(browser.editing)
        XCTAssertEqual(browser.typed, "otters")
        browser.dismiss()
        field.assertClosed()
    }

    /// ⌘K's site goes first too. The field stays, for the page now.
    func testDismissTakesTheSiteOutOfTabSearch() {
        for empty in [false, true] {
            if empty {
                browser.newTab()
            }
            browser.summon()
            browser.siteChip = AddressFieldWindow.site
            browser.typed = "otters"
            browser.dismiss()
            XCTAssertNil(browser.siteChip)
            XCTAssertFalse(browser.summoning)
            XCTAssertEqual(browser.fieldMode, empty ? .blank : .thisTab)
            XCTAssertEqual(browser.typed, "otters")
            browser.typed = ""
            browser.dismiss()
        }
    }

    /// The address bar's field over an empty tab goes, and the tab's own field
    /// comes back, empty, asking for the keys.
    func testDismissInTheBarGivesTheEmptyTabItsFieldBack() {
        browser.prefs.addressLine = true
        browser.prefs.floatingAddressOnCommand = false
        browser.folded = false
        let blank = browser.newTab()
        browser.edit()
        XCTAssertTrue(browser.editingInline)
        browser.typed = "otters"
        let asked = browser.focusRequest
        browser.dismiss()
        XCTAssertFalse(browser.editingInline)
        XCTAssertTrue(browser.fieldShowing)
        XCTAssertEqual(browser.typed, "")
        XCTAssertEqual(browser.activeID, blank.id)
        XCTAssertEqual(browser.focusRequest, asked + 1)
    }

    /// An empty tab has nothing behind its field: dismissing leaves the tab
    /// and its words, out of ⌘K.
    func testDismissLeavesAnEmptyTabAndItsWords() {
        let blank = browser.newTab()
        browser.typed = "otters"
        browser.summon()
        browser.dismiss()
        XCTAssertFalse(browser.summoning)
        XCTAssertEqual(browser.fieldMode, .blank)
        XCTAssertEqual(browser.typed, "otters")
        XCTAssertEqual(browser.activeID, blank.id)
        XCTAssertTrue(browser.fieldShowing)
    }

    /// The empty half goes with its field, words and all, but its site first.
    func testDismissClosesAnEmptyHalf() {
        browser.startSplit()
        browser.siteChip = AddressFieldWindow.site
        browser.typed = "otters"
        browser.dismiss()
        XCTAssertNil(browser.siteChip)
        XCTAssertNotNil(browser.activeSplit)
        browser.dismiss()
        XCTAssertNil(browser.activeSplit)
        XCTAssertEqual(browser.activeID, field.home.id)
        XCTAssertEqual(field.row, ["home"])
        field.assertClosed()
    }

    // MARK: - splits

    /// The empty half comes up in front with an empty field of its own,
    /// whatever was up over the page.
    func testASplitBringsAnEmptyFieldOfItsOwn() throws {
        for raise in [{ (_: Browser) in }, { $0.edit() }, { $0.launch() }, { $0.summon() }] {
            raise(browser)
            browser.typed = "otters"
            let asked = browser.focusRequest
            browser.startSplit()
            let blank = try XCTUnwrap(browser.active)
            XCTAssertTrue(blank.isBlank)
            XCTAssertEqual(browser.activeSplit?.tabs, [field.home.id, blank.id])
            XCTAssertEqual(browser.fieldMode, .blank)
            XCTAssertTrue(browser.fieldShowing)
            XCTAssertFalse(browser.launching)
            XCTAssertFalse(browser.summoning)
            XCTAssertFalse(browser.editingInline)
            XCTAssertEqual(browser.typed, "")
            XCTAssertEqual(browser.offers, [])
            XCTAssertGreaterThan(browser.focusRequest, asked)

            browser.typed = "http://127.0.0.1:9/beside"
            browser.submit()
            XCTAssertEqual(blank.address?.lastPathComponent, "beside")
            XCTAssertEqual(field.home.address?.lastPathComponent, "home")
            field.assertClosed()
            browser.close(blank)
        }
    }

    /// The empty half's field is the tab's own, as any empty tab's is: a click
    /// in the address bar takes it there, and a page the tab is sent to from
    /// elsewhere leaves none over it.
    func testAnEmptyHalfsFieldIsTheTabsOwn() throws {
        browser.prefs.addressLine = true
        browser.folded = false
        for add in [{ (b: Browser) in b.startSplit() }, { $0.addPaneToSplit() }] {
            browser.edit()
            add(browser)
            let blank = try XCTUnwrap(browser.active)
            XCTAssertTrue(blank.isBlank)
            XCTAssertEqual(browser.addressMode, .closed)
            XCTAssertTrue(browser.fieldShowing)

            // What AddressLine does with a click, only with no field raised.
            browser.edit(inAddressLine: true)
            XCTAssertTrue(browser.editingInline)
            browser.closeField()

            blank.go(to: AddressFieldWindow.page("sent"))
            XCTAssertFalse(browser.fieldShowing)
        }
        XCTAssertEqual(browser.activeSplit?.tabs.count, 3)
    }

    /// A third page, beside the one with the keys.
    func testAddingAPageToASplit() throws {
        field.addPage("other")
        browser.openInSplit(try XCTUnwrap(browser.tabs.last))
        browser.focusPane(field.home)
        let pair = try XCTUnwrap(browser.activeSplit)
        XCTAssertEqual(pair.tabs.count, 2)
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }, { $0.summon() }] {
            raise(browser)
            browser.typed = "otters"
            browser.addPaneToSplit()
            let blank = try XCTUnwrap(browser.active)
            XCTAssertTrue(blank.isBlank)
            XCTAssertEqual(browser.activeSplit?.tabs, [field.home.id, blank.id, pair.tabs[1]])
            XCTAssertEqual(browser.fieldMode, .blank)
            XCTAssertFalse(browser.launching)
            XCTAssertFalse(browser.summoning)
            XCTAssertEqual(browser.typed, "")
            browser.dismiss()
            XCTAssertEqual(browser.activeSplit?.tabs, pair.tabs)
            browser.focusPane(field.home)
        }
    }

    /// From one half to the other the field goes, and comes back with the
    /// empty half.
    func testTheFieldGoesWithTheHalfItIsIn() throws {
        browser.startSplit()
        let blank = try XCTUnwrap(browser.active)
        browser.focusPane(field.home)
        field.assertClosed()
        XCTAssertFalse(browser.fieldShowing)
        browser.edit()
        let asked = browser.focusRequest
        browser.focusPane(blank)
        XCTAssertTrue(browser.fieldShowing)
        XCTAssertEqual(browser.fieldMode, .blank)
        XCTAssertEqual(browser.typed, "")
        XCTAssertEqual(browser.focusRequest, asked + 1)
    }

    // MARK: - peeks

    /// Every way a peek goes away takes the field raised for it along.
    func testTheFieldGoesWithItsPeek() {
        let ways: [(String, (Browser) -> Void)] = [
            ("dismissed", { $0.dismissPeek() }),
            ("closed", { $0.closePeek() }),
            ("kept as a tab", { $0.keepPeek(instant: true) }),
            ("another over it", { $0.peek(AddressFieldWindow.page("second"), from: $0.peekTab ?? self.field.home) }),
            ("laid out with the others", { $0.openPeekMission() }),
        ]
        for (name, away) in ways {
            browser.select(field.home)
            browser.peek(AddressFieldWindow.page("peek"), from: field.home)
            browser.edit()
            XCTAssertTrue(browser.editingPeek, name)
            browser.typed = "otters"
            away(browser)
            field.assertClosed(name)
            XCTAssertFalse(browser.editingPeek, name)
            XCTAssertEqual(field.home.address?.lastPathComponent, "home", name)
            browser.closePeekMission()
            browser.closePeek()
        }
    }

    /// A field raised for the page after the peek has gone isn't the peek's.
    func testAPeekGoneTakesNoOtherField() {
        browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        browser.summon()
        browser.typed = "otters"
        XCTAssertFalse(browser.editingPeek)
        browser.closePeek()
        XCTAssertTrue(browser.editing)
        XCTAssertEqual(browser.fieldMode, .switcher)
        XCTAssertEqual(browser.typed, "otters")
    }

    /// Going to an empty tab with a peek's field up: the peek's words go, and
    /// the tab's own draft is what is shown.
    func testLeavingAPeeksFieldForAnEmptyTabShowsItsOwnWords() {
        browser.prefs.peekStays = true
        let blank = browser.newTab()
        browser.typed = "its own"
        browser.select(field.home)
        browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        browser.edit()
        browser.typed = "the peek's"
        browser.select(blank)
        XCTAssertFalse(browser.peekInFront)
        XCTAssertFalse(browser.editingPeek)
        XCTAssertEqual(browser.typed, "its own")

        browser.select(field.home)
        XCTAssertTrue(browser.peekInFront)
        XCTAssertFalse(browser.editing, "back with its peek, without the field")
    }

    // MARK: - closing the field

    /// While ⌘K is up, ⌃Tab walks the row. Once it is put away by any of its
    /// own ways, the switcher comes up again.
    func testTheTabSwitcherIsBackOnceTabSearchIsPutAway() {
        let other = field.addPage("other")
        let ways: [(String, (Browser) -> Void)] = [
            ("dismissed", { $0.dismiss() }),
            ("⌘W", { $0.closeFront() }),
            ("⌘K again", { $0.searchTabsKey() }),
            ("Return", { $0.submit() }),
            ("a row clicked", { $0.take($0.offers[0]) }),
            ("another tab", { $0.select(other) }),
            ("⌘L and away", { $0.edit()
                $0.dismiss() }),
        ]
        for (name, away) in ways {
            browser.select(field.home)
            XCTAssertTrue(browser.allowsTabSwitcher, name)
            browser.summon()
            XCTAssertFalse(browser.allowsTabSwitcher, name)
            away(browser)
            field.assertClosed(name)
            XCTAssertTrue(browser.allowsTabSwitcher, name)
        }
    }

    /// The same when a page comes in front of the field, over a page or an
    /// empty tab.
    func testD06TabSearchEndsWhenAPageComesInFront() {
        let link = AddressFieldWindow.page("link")
        let ways: [(String, (Browser) -> Void)] = [
            ("a link from another app", { $0.arrive(link) }),
            ("a page opened in front", { $0.open(link, foreground: true) }),
            ("a bookmark", { $0.openBookmark(link) }),
            ("a page visited", { $0.visit(link) }),
            ("a private tab", { $0.openShy(link) }),
            ("a closed tab reopened", { $0.reopen() }),
        ]
        for empty in [false, true] {
            for (name, comes) in ways {
                let message = "\(name), over an empty tab: \(empty)"
                browser.select(field.home)
                browser.close(field.addPage("closed"))
                if empty {
                    browser.newTab()
                }
                field.addPage("other")
                browser.summon()
                browser.stepSummon()
                comes(browser)
                field.assertClosed(message)
                XCTAssertFalse(browser.cycling, message)
                XCTAssertTrue(browser.allowsTabSwitcher, message)
                let front = browser.activeID
                browser.landSummon()
                XCTAssertEqual(browser.activeID, front, "\(message): ⌘ let go of goes nowhere")
            }
        }
    }

    func testTabSearchStaysUpWhileAPageOpensBehind() {
        browser.summon()
        browser.typed = "oth"
        browser.open(AddressFieldWindow.page("other"), foreground: false)
        XCTAssertTrue(browser.editing)
        XCTAssertTrue(browser.summoning)
        XCTAssertEqual(browser.typed, "oth")
        XCTAssertFalse(browser.allowsTabSwitcher)
    }
}

/// Hears of each change of the field's mode as a view that reads it does, just
/// before it is made: `heard` is the mode each change left.
@MainActor
private final class ModeWatch {
    var heard: [AddressMode] = []
    private let browser: Browser

    init(_ browser: Browser) {
        self.browser = browser
        listen()
    }

    private func listen() {
        withObservationTracking {
            _ = browser.addressMode
        } onChange: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else {
                    return
                }
                self.heard.append(self.browser.addressMode)
                self.listen()
            }
        }
    }
}

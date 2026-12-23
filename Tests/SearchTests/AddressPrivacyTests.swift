import AppKit
import XCTest
@testable import Search

/// What the address field keeps to itself: words typed in private, another
/// space's history, and a name and password in an address. Also what a switch
/// of space, one of Search's own pages, a command and ⇧⌘B do to the field.
/// Every question it asks goes to a server on this Mac that counts them.
@MainActor
final class AddressPrivacyTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    // MARK: - words put away in ⌘T

    func testWordsPutAwayComeBackOverTheSamePage() async throws {
        for (shy, again) in [(false, false), (false, true), (true, false), (true, true)] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let page = shy ? world.privatePage() : world.home
            browser.launch()
            browser.typed = "violet fern"
            // Escape, or ⌘T pressed again.
            again ? browser.launch() : browser.dismiss()
            world.assertFieldAway("private \(shy)")

            browser.launch()
            XCTAssertEqual(browser.typed, "violet fern", "private \(shy)")
            try await world.assertSent(shy ? [] : ["/violet fern"], "private \(shy)")
            browser.submit()
            XCTAssertEqual(browser.active?.shy, shy, "a private page's new tab is private")
            XCTAssertNotEqual(browser.activeID, page.id)

            browser.launch()
            XCTAssertEqual(browser.typed, "", "words that opened a tab are not a draft")
        }
    }

    func testWordsPutAwayWaitThroughAVisitToAnotherSpace() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.launch()
        browser.typed = "violet fern"
        browser.dismiss()
        world.addSpace(at: World.elsewhere)
        browser.switchSpace(to: world.space)
        XCTAssertEqual(browser.activeID, world.home.id)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
    }

    /// Words brought from ⌘L take the place of those waiting, for good.
    func testWordsBroughtAlongReplaceThoseWaiting() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.waitingDraft(browser)
        browser.edit()
        browser.typed = "amber moss"
        browser.launch()
        XCTAssertEqual(browser.typed, "amber moss")
        browser.typed = ""
        browser.edit()
        browser.edit()
        XCTAssertFalse(browser.editing)
        browser.launch()
        XCTAssertEqual(browser.typed, "")
    }

    func testWordsPutAwayStayInTheirWindow() throws {
        let world = try World()
        defer { world.close() }
        world.browser.launch()
        world.browser.typed = "violet fern"
        world.browser.dismiss()
        let second = world.anotherWindow()
        second.launch()
        XCTAssertTrue(second.launching)
        XCTAssertEqual(second.typed, "")
    }

    /// Typed over a regular page, they are nothing a private one must not show.
    func testRegularWordsPutAwayComeBackOverAPrivatePage() async throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.waitingDraft(browser)
        let page = world.privatePage()
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
        try await world.assertSent([])
        // Put away as they were, they still wait over the page they came from.
        browser.dismiss()
        browser.select(world.home)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
        try await world.assertSent(["/violet fern"])
        browser.dismiss()

        // Used in private, they are gone everywhere.
        browser.select(page)
        browser.launch()
        browser.submit()
        browser.select(world.home)
        browser.launch()
        XCTAssertEqual(browser.typed, "")
    }

    func testPrivateWordsPutAwayMoveToAPrivateTab() async throws {
        for apart in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            _ = world.privatePage()
            World.waitingDraft(browser)
            browser.select(world.home)
            world.set(\.newTabsArePrivate, true)
            world.set(\.privateTabsInSeparateWindow, apart)
            browser.launch()
            let holder = apart ? try XCTUnwrap(world.privateWindow) : browser
            XCTAssertEqual(holder.active?.shy, true)
            XCTAssertEqual(holder.typed, "violet fern")
            try await world.assertSent([])
        }
    }

    func testWordsPutAwayComeBackInThePrivateWindow() async throws {
        let world = try World()
        defer { world.close() }
        let secret = world.openPrivateWindow()
        secret.active?.restore(url: World.page, title: "Private")
        secret.closeField()
        World.waitingDraft(secret)
        secret.launch()
        XCTAssertEqual(secret.typed, "violet fern")
        try await world.assertSent([])
    }

    /// D01: they came back over any page, and were sent from a regular one.
    func testD01PrivateWordsStayOutOfARegularPage() async throws {
        // Escape, ⌘T again, and ⌘, for Settings.
        for putAway in [{ $0.dismiss() }, { $0.launch() }, { $0.tuning = true }] as [(Browser) -> Void] {
            for inLine in [false, true] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                world.set(\.addressLine, inLine)
                let page = world.privatePage()
                World.newTab(browser)
                putAway(browser)
                browser.select(world.home)
                browser.launch()
                XCTAssertTrue(browser.launching)
                XCTAssertEqual(browser.typed, "")
                browser.edit(inAddressLine: inLine)
                XCTAssertEqual(browser.typed, World.page.absoluteString, "nor do they follow to ⌘L")
                try await world.assertSent([], "in the address bar \(inLine)")
                browser.dismiss()

                // Back in private they are waiting still, and still not sent.
                browser.select(page)
                browser.launch()
                XCTAssertEqual(browser.typed, "violet fern")
                browser.edit(inAddressLine: inLine)
                XCTAssertEqual(browser.typed, "violet fern")
                try await world.assertSent([], "in the address bar \(inLine)")
            }
        }
    }

    func testD01PrivateWordsStayOutOfAGroupsNewTab() async throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.set(\.usesTabGroups, true)
        world.set(\.newTabsArePrivate, true)
        _ = world.privatePage()
        World.waitingDraft(browser)
        browser.select(world.home)
        browser.newTab(inGroup: browser.addTabGroup(containing: world.home))
        XCTAssertTrue(browser.launching)
        XCTAssertEqual(browser.typed, "")
        try await world.assertSent([])
    }

    func testD01WordsPutAwayStayInTheirSpace() async throws {
        for shy in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            if shy {
                _ = world.privatePage()
            }
            World.waitingDraft(browser)
            world.addSpace(at: World.elsewhere, sharesSignIns: false)
            let there = browser.spaceID
            browser.launch()
            XCTAssertTrue(browser.launching)
            XCTAssertEqual(browser.typed, "", "private \(shy)")
            try await world.assertSent([], "private \(shy)")
            // Private here is not private there.
            browser.dismiss()
            _ = world.privatePage()
            browser.launch()
            XCTAssertEqual(browser.typed, "", "private \(shy)")
            browser.typed = "amber moss"
            browser.dismiss()

            // Each space has its own waiting.
            browser.switchSpace(to: world.space)
            browser.launch()
            XCTAssertEqual(browser.typed, "violet fern", "private \(shy)")
            browser.dismiss()
            browser.switchSpace(to: there)
            browser.launch()
            XCTAssertEqual(browser.typed, "amber moss", "private \(shy)")
        }
    }

    /// Changed over a private page, regular words are private from then on.
    func testD01RegularWordsChangedInPrivateStayThere() async throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.waitingDraft(browser)
        let page = world.privatePage()
        browser.launch()
        browser.typed = "violet fern moss"
        browser.dismiss()
        browser.select(world.home)
        browser.launch()
        XCTAssertEqual(browser.typed, "")
        try await world.assertSent([])
        browser.dismiss()
        browser.select(page)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern moss")
    }

    func testD01AnEmptyPrivateFieldHidesNoRegularWords() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        let page = world.privatePage()
        browser.launch()
        browser.dismiss()
        browser.select(world.home)
        World.waitingDraft(browser)
        browser.select(page)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
    }

    /// The only tab moved from under the field leaves a regular one there,
    /// whichever key the words have been handed to since.
    func testD01PrivateWordsDoNotOutstayTheirPage() async throws {
        for next in [{ _ in }, { $0.edit() }, { $0.summon() }] as [(Browser) -> Void] {
            for toSpace in [false, true] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                let page = world.onlyPrivatePage()
                World.newTab(browser)
                next(browser)
                XCTAssertEqual(browser.typed, "violet fern")
                world.moveAway(page, toSpace: toSpace)

                XCTAssertEqual(browser.active?.shy, false)
                XCTAssertEqual(browser.fieldMode, .blank, "to a space \(toSpace)")
                XCTAssertFalse(browser.editing, "to a space \(toSpace)")
                XCTAssertEqual(browser.typed, "", "to a space \(toSpace)")
                browser.active?.restore(url: World.elsewhere, title: "Elsewhere")
                browser.launch()
                XCTAssertEqual(browser.typed, "", "to a space \(toSpace)")
                try await world.assertSent([], "to a space \(toSpace)")
            }
        }
    }

    /// An empty private tab takes its words with it.
    func testD01PrivateWordsLeaveWithTheirEmptyTab() throws {
        for toSpace in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let empty = world.onlyPrivatePage(blank: true)
            browser.typed = "violet fern"
            world.moveAway(empty, toSpace: toSpace)
            XCTAssertEqual(browser.active?.shy, false)
            XCTAssertEqual(browser.typed, "", "to a space \(toSpace)")
            XCTAssertEqual(empty.draft, "violet fern", "to a space \(toSpace)")
        }
    }

    // MARK: - words moved to a private tab

    func testWordsMoveToAPrivateTabWithoutBeingSent() async throws {
        for raise in [World.pageAddress, World.tabSearch, World.waitingDraft] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            raise(browser)
            world.set(\.newTabsArePrivate, true)
            browser.launch()

            let tab = try XCTUnwrap(browser.active)
            XCTAssertTrue(tab.shy)
            XCTAssertTrue(tab.isBlank)
            XCTAssertFalse(browser.launching)
            XCTAssertEqual(browser.typed, "violet fern")
            // Typed over a regular page a moment ago, the question was not
            // out yet, and the private tab takes it back.
            try await world.assertSent([])
            XCTAssertEqual(world.home.address, World.page)

            // They are that tab's alone.
            browser.select(world.home)
            XCTAssertEqual(browser.typed, "")
            world.set(\.newTabsArePrivate, false)
            browser.launch()
            XCTAssertEqual(browser.typed, "")
            browser.select(tab)
            XCTAssertEqual(browser.typed, "violet fern")
            try await world.assertSent([])
        }
    }

    /// They are the tab's from the start, so ⌘K over it doesn't lose them.
    func testWordsMovedToAPrivateTabOutlastATabSearch() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.pageAddress(browser)
        world.set(\.newTabsArePrivate, true)
        browser.launch()
        let tab = try XCTUnwrap(browser.active)
        XCTAssertTrue(tab.shy)
        browser.summon()
        browser.select(world.home)
        browser.select(tab)
        XCTAssertEqual(browser.typed, "violet fern")
    }

    /// The page's own address, which ⌘L put there and nobody typed, stays the
    /// page's.
    func testThePagesAddressStaysOutOfAPrivateTab() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.edit()
        XCTAssertNotEqual(browser.typed, "")
        world.set(\.newTabsArePrivate, true)
        browser.launch()

        let tab = try XCTUnwrap(browser.active)
        XCTAssertTrue(tab.shy)
        XCTAssertEqual(browser.typed, "")
        XCTAssertEqual(tab.draft, "")
    }

    /// Deliberate, and the one way words cross into another window.
    func testWordsMoveToThePrivateWindow() async throws {
        for raise in [World.pageAddress, World.tabSearch, World.waitingDraft] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            raise(browser)
            world.set(\.newTabsArePrivate, true)
            world.set(\.privateTabsInSeparateWindow, true)
            browser.launch()

            let secret = try XCTUnwrap(world.privateWindow)
            XCTAssertEqual(secret.active?.shy, true)
            XCTAssertEqual(secret.active?.isBlank, true)
            XCTAssertEqual(secret.typed, "violet fern")
            world.assertFieldAway("the window they were typed in")
            XCTAssertEqual(browser.tabs.map(\.id), [world.home.id])
            XCTAssertEqual(world.home.address, World.page)
            try await world.assertSent([])

            world.set(\.newTabsArePrivate, false)
            browser.launch()
            XCTAssertEqual(browser.typed, "", "nothing is left for ⌘T here")
        }
    }

    /// Words not sent are only ever in memory, wherever they wait.
    func testWaitingWordsAreNotSaved() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.waitingDraft(browser)
        browser.newTab()
        browser.typed = "violet fern"
        _ = world.privatePage()
        browser.launch()
        browser.typed = "violet fern moss"
        browser.dismiss()
        browser.newShyTab()
        browser.typed = "violet fern vine"
        browser.select(world.home)

        browser.writeSession(now: true)
        Browsers.save(now: true)
        Disk.drain()
        let files = FileManager.default.enumerator(at: Store.folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []
        let saved = files.compactMap { try? Data(contentsOf: $0) }
        XCTAssertTrue(saved.contains { $0.range(of: Data("127.0.0.1:9".utf8)) != nil }, "the page is saved")
        XCTAssertFalse(saved.contains { $0.range(of: Data("violet fern".utf8)) != nil })
    }

    // MARK: - what a private field asks and offers

    func testNothingTypedInPrivateIsSent() async throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        func type(_ words: String, in field: Browser) {
            field.typed = ""
            field.typed = words
            // Its own engine's site in the field is asked for elsewhere.
            field.siteChip = World.engine
            field.typed = words + " moss"
        }
        browser.edit()
        type("control", in: browser)
        try await world.assertSent(["/control moss"], "a regular page's field is asked for")
        browser.dismiss()
        browser.dismiss()

        let page = world.privatePage()
        browser.edit()
        XCTAssertEqual(browser.fieldMode, .thisTab)
        type("over a page", in: browser)
        try await world.assertSent([])
        browser.dismiss()
        browser.dismiss()
        browser.launch()
        XCTAssertEqual(browser.fieldMode, .newTab)
        type("for a new tab", in: browser)
        try await world.assertSent([])
        browser.typed = ""
        browser.dismiss()

        browser.newShyTab()
        XCTAssertNotEqual(browser.activeID, page.id)
        XCTAssertEqual(browser.fieldMode, .blank)
        type("on an empty tab", in: browser)
        try await world.assertSent([])

        let secret = world.openPrivateWindow()
        type("in the private window", in: secret)
        try await world.assertSent([])
    }

    func testAPrivateFieldOffersNoRecentPlacesOrPastSearches() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.set(\.recentInNewTab, true)
        world.set(\.keywords, [Keyword(keyword: "zz", template: World.shortcut)])
        browser.history.record(World.visited, title: "Kettlebell club")
        browser.history.record(try XCTUnwrap(World.engine.url(for: "violet fern")), title: "Search")
        browser.history.record(try XCTUnwrap(Engine.url(for: "violet vine", template: World.shortcut)), title: "Site")

        /// Rows from the history alone, for an empty ⌘T, the engine's site
        /// in the field and a site's shortcut.
        func offered() -> [[String]] {
            browser.launch()
            let recent = browser.offers.filter { $0.kind == .visited }.map(\.title)
            browser.siteChip = World.engine
            browser.typed = "violet"
            let site = browser.offers.filter { $0.kind == .searched }.map(\.key)
            browser.siteChip = nil
            browser.typed = "zz violet v"
            let shortcut = browser.offers.filter { $0.kind == .searched && $0.title.isEmpty }.map(\.key)
            browser.typed = ""
            browser.dismiss()
            return [recent.filter { $0 == "Kettlebell club" }, site, shortcut]
        }
        XCTAssertEqual(offered(), [["Kettlebell club"], ["violet fern"], ["zz violet vine"]])
        _ = world.privatePage()
        XCTAssertEqual(offered(), [[], [], []])
    }

    // MARK: - spaces

    func testASeparateSpaceOffersOnlyItsOwnHistory() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.set(\.recentInNewTab, true)
        let search = try XCTUnwrap(World.engine.url(for: "violet fern"))
        browser.history.record(World.visited, title: "Kettlebell club")
        browser.history.record(search, title: "Search")
        /// Rows for an empty ⌘T, for words, and for a site; and the ending.
        func offered() -> [String] {
            browser.launch()
            var rows = browser.offers.map(\.title)
            browser.typed = "kettlebell"
            rows += browser.offers.map(\.title)
            browser.typed = "127.0.0.1:9/vis"
            rows.append(browser.completed)
            browser.siteChip = World.engine
            browser.typed = "violet"
            rows += browser.offers.map(\.key)
            browser.typed = ""
            browser.dismiss()
            return rows
        }
        let here = offered()
        XCTAssertGreaterThanOrEqual(here.filter { $0 == "Kettlebell club" }.count, 2)
        XCTAssertTrue(here.contains("violet fern"))
        XCTAssertTrue(here.contains { $0.hasSuffix("/visited") }, "\(here)")

        world.addSpace(at: World.elsewhere, sharesSignIns: false)
        let there = offered()
        XCTAssertFalse(there.contains("Kettlebell club"))
        XCTAssertFalse(there.contains("violet fern"))
        XCTAssertFalse(there.contains { $0.hasSuffix("/visited") }, "\(there)")
    }

    /// Words in the field all along, so only the site's change reads them again.
    func testASitePutBackOffersWhatWasSearchedForSince() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        func searched() -> [String] {
            browser.offers.filter { $0.kind == .searched }.map(\.key)
        }
        browser.edit()
        browser.typed = "violet"
        browser.siteChip = World.engine
        XCTAssertEqual(searched(), [])
        browser.history.record(try XCTUnwrap(World.engine.url(for: "violet fern")), title: "Search")
        browser.siteChip = nil
        browser.siteChip = World.engine
        XCTAssertEqual(searched(), ["violet fern"])
    }

    /// The engine's site stays in the field when both spaces have an empty
    /// tab in front. What it was searched for in the first must not.
    func testPastSearchesDoNotFollowTheFieldToASeparateSpace() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.history.record(try XCTUnwrap(World.engine.url(for: "violet fern")), title: "Search")
        browser.newTab()
        browser.edit()
        browser.siteChip = World.engine
        browser.typed = "violet"
        XCTAssertTrue(browser.offers.contains { $0.key == "violet fern" })
        browser.addSpace(named: "Separate", sharesSignIns: false)
        XCTAssertEqual(browser.active?.isBlank, true)
        XCTAssertFalse(browser.offers.contains { $0.key == "violet fern" })
        browser.siteChip = World.engine
        browser.typed = "violet"
        XCTAssertFalse(browser.offers.contains { $0.key == "violet fern" })
    }

    func testAnAnswerStaysInTheSpaceItWasAskedFrom() async throws {
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal() }
        let world = try World(["/violet": .init(
            type: "application/json",
            body: #"["violet",["violet moss"]]"#,
            beforeHeaders: gate
        )])
        defer { world.close() }
        let browser = world.browser
        browser.edit()
        browser.typed = "violet"
        try await world.assertSent(["/violet"])
        browser.addSpace(named: "Second")
        gate.signal()
        try await world.assertSent([])
        XCTAssertTrue(browser.offers.isEmpty)
    }

    /// Words up in the field as the space changes go no further with it.
    func testASpaceWithAPageArrivesWithTheFieldAway() async throws {
        for (shy, raise) in [(false, World.pageAddress), (false, World.newTab), (true, World.newTab)] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            world.addSpace(at: World.elsewhere)
            let there = browser.spaceID
            browser.switchSpace(to: world.space)
            let left = shy ? world.privatePage() : world.home
            raise(browser)
            browser.switchSpace(to: there)

            world.assertFieldAway()
            XCTAssertEqual(browser.active?.address, World.elsewhere)
            try await world.assertSent([])
            browser.edit()
            XCTAssertEqual(browser.typed, World.elsewhere.absoluteString, "this page's address")
            browser.dismiss()
            browser.launch()
            XCTAssertEqual(browser.typed, "")
            browser.dismiss()
            browser.switchSpace(to: world.space)
            XCTAssertEqual(browser.activeID, left.id)
            XCTAssertEqual(left.address, World.page)
            world.assertFieldAway()
        }
    }

    func testASpaceWithAnEmptyTabArrivesReadyToType() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.pageAddress(browser)
        browser.addSpace(named: "Second")
        let empty = try XCTUnwrap(browser.active)
        XCTAssertTrue(empty.isBlank)
        XCTAssertTrue(browser.fieldShowing)
        XCTAssertEqual(browser.typed, "")
        browser.typed = World.visited.absoluteString
        browser.submit()
        XCTAssertEqual(empty.address, World.visited, "Return fills the empty tab")
        XCTAssertEqual(browser.tabs.map(\.id), [empty.id])
        browser.switchSpace(to: world.space)
        XCTAssertEqual(world.home.address, World.page)
    }

    /// Its field is the tab's own: a page the tab is sent to from elsewhere
    /// leaves none over it.
    func testTheFieldOfASpacesEmptyTabIsTheTabsOwn() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.newTab()
        let there = browser.spaceID
        world.addSpace(at: World.elsewhere)
        browser.edit()
        browser.switchSpace(to: there)

        let blank = try XCTUnwrap(browser.active)
        XCTAssertTrue(blank.isBlank)
        XCTAssertEqual(browser.addressMode, .closed)
        XCTAssertTrue(browser.fieldShowing)
        blank.go(to: World.elsewhere)
        XCTAssertFalse(browser.fieldShowing)
    }

    /// Only ⌘T's words wait for it: ⌘L's were for the page, ⌘K's for finding
    /// a tab, in a space with a page or an empty tab in front.
    func testOnlyNewTabWordsWaitThroughASwitchOfSpace() throws {
        for (raise, empty) in [(World.pageAddress, false), (World.tabSearch, false), (World.tabSearch, true)] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let front = empty ? browser.newTab() : world.home
            raise(browser)
            browser.addSpace(named: "Second")
            XCTAssertEqual(browser.typed, "")
            browser.switchSpace(to: world.space)
            XCTAssertEqual(browser.activeID, front.id)
            XCTAssertEqual(browser.typed, "", "an empty tab in front: \(empty)")
            browser.dismiss()
            browser.select(world.home)
            browser.launch()
            XCTAssertTrue(browser.launching)
            XCTAssertEqual(browser.typed, "", "an empty tab in front: \(empty)")
        }
    }

    /// Passing through a space with an empty tab in front.
    func testASpacesNewTabWordsOutlastAVisitWithTheFieldUp() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.addSpace(at: World.elsewhere)
        let there = browser.spaceID
        World.waitingDraft(browser)
        browser.newTab()
        browser.switchSpace(to: world.space)
        browser.launch()
        browser.switchSpace(to: there)
        browser.switchSpace(to: world.space)
        browser.switchSpace(to: there)
        browser.dismiss()
        browser.select(try XCTUnwrap(browser.tabs.first { $0.address == World.elsewhere }))
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
    }

    /// An empty tab's words wait in it, a private one's unsent.
    func testD02AnEmptyTabsWordsWaitThroughASwitchOfSpace() async throws {
        for shy in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let empty = shy ? browser.newShyTab() : browser.newTab()
            browser.typed = "violet fern"
            browser.addSpace(named: "Second")
            let there = browser.spaceID
            let other = try XCTUnwrap(browser.active)
            XCTAssertEqual(browser.typed, "", "private \(shy)")
            try await world.assertSent([], "private \(shy)")
            browser.typed = "amber moss"
            browser.switchSpace(to: world.space)
            XCTAssertEqual(browser.activeID, empty.id)
            XCTAssertTrue(browser.fieldShowing)
            XCTAssertEqual(browser.typed, "violet fern", "private \(shy)")
            try await world.assertSent(shy ? [] : ["/violet fern"], "private \(shy)")
            browser.switchSpace(to: there)
            XCTAssertEqual(browser.activeID, other.id)
            XCTAssertEqual(browser.typed, "amber moss", "each space's own")
        }
    }

    /// ⌘T's words are its space's draft, private over a private page.
    func testD02NewTabWordsWaitThroughASwitchOfSpace() async throws {
        for shy in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let page = shy ? world.privatePage() : world.home
            World.newTab(browser)
            world.addSpace(at: World.elsewhere)
            browser.launch()
            XCTAssertEqual(browser.typed, "", "private \(shy)")
            browser.dismiss()
            browser.switchSpace(to: world.space)
            XCTAssertEqual(browser.activeID, page.id)
            world.assertFieldAway("private \(shy)")
            if shy {
                browser.select(world.home)
                browser.launch()
                XCTAssertEqual(browser.typed, "", "private words over a regular page")
                browser.dismiss()
                browser.select(page)
            }
            try await world.assertSent([], "private \(shy)")
            browser.launch()
            XCTAssertEqual(browser.typed, "violet fern", "private \(shy)")
            try await world.assertSent(shy ? [] : ["/violet fern"], "private \(shy)")
        }
    }

    /// Whichever key raised it over a page or an empty tab, the field is the
    /// arriving empty tab's own: its mode, words and rows.
    func testD06ASwitchOfSpaceClosesTheField() throws {
        for raise in [World.newTab, World.tabSearch, World.pageAddress] {
            for (empty, waiting) in [(false, ""), (false, "waiting words"), (true, ""), (true, "waiting words")] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                browser.addSpace(named: "Second")
                let there = browser.spaceID
                let arriving = try XCTUnwrap(browser.active)
                browser.typed = waiting
                browser.switchSpace(to: world.space)
                // ⌘T over an empty tab opens no floating field.
                if empty {
                    browser.newTab()
                    browser.summon()
                } else {
                    raise(browser)
                }
                browser.switchSpace(to: there)

                let message = "\(waiting), from an empty tab: \(empty)"
                XCTAssertFalse(browser.launching, message)
                XCTAssertFalse(browser.summoning, message)
                XCTAssertEqual(browser.fieldMode, .blank, message)
                XCTAssertEqual(browser.typed, waiting, message)
                XCTAssertFalse(browser.offers.contains { $0.tab != nil }, message)
                browser.typed = World.visited.absoluteString
                browser.submit()
                XCTAssertEqual(browser.activeID, arriving.id, "\(message): Return fills the empty tab")
                XCTAssertEqual(arriving.address, World.visited, message)
                XCTAssertEqual(browser.tabs.count, 1, message)
            }
        }
    }

    /// Escape and ⌘T there, then another tab: the words are still the tab's,
    /// changes included, and not ⌘T's.
    func testD06AnArrivingTabsWordsStayItsOwn() throws {
        for raise in [World.newTab, World.tabSearch] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            world.addSpace(at: World.elsewhere)
            let there = browser.spaceID
            let page = try XCTUnwrap(browser.active)
            let empty = browser.newTab()
            browser.typed = "waiting"
            browser.switchSpace(to: world.space)
            raise(browser)
            browser.switchSpace(to: there)
            browser.dismiss()
            XCTAssertEqual(browser.typed, "waiting")
            browser.typed = "waiting words"
            browser.select(page)
            browser.launch()
            XCTAssertEqual(browser.typed, "", "not ⌘T's")
            browser.dismiss()
            browser.select(empty)
            XCTAssertEqual(browser.typed, "waiting words")
        }
    }

    func testD06TheGroupIsLeftBehindOnASwitchOfSpace() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.set(\.usesTabGroups, true)
        browser.newTab(inGroup: browser.addTabGroup(containing: world.home))
        XCTAssertTrue(browser.launching)
        browser.addSpace(named: "Second")
        let asked = browser.focusRequest
        browser.openBlankTabFromMenu()
        XCTAssertNotEqual(browser.focusRequest, asked, "Open Blank Tab asks for the keys")
        XCTAssertFalse(browser.launching)
    }

    func testD06ASwitchOfSpaceLeavesTheSiteBehind() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.newTab()
        browser.siteChip = World.engine
        browser.typed = "violet fern"
        browser.addSpace(named: "Second")
        XCTAssertNil(browser.siteChip)
        browser.switchSpace(to: world.space)
        XCTAssertEqual(browser.typed, "violet fern")
    }

    // MARK: - Search's own pages

    func testOnlyAnUnusedRegularTabBecomesSettings() throws {
        for (shy, words) in [(false, ""), (false, "violet fern"), (true, "")] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            let empty = shy ? browser.newShyTab() : browser.newTab()
            browser.edit()
            browser.typed = words
            browser.tuning = true
            let settings = try XCTUnwrap(browser.active)
            XCTAssertEqual(settings.page?.kind, .settings)
            XCTAssertFalse(settings.shy)
            XCTAssertEqual(settings.id == empty.id, !shy && words.isEmpty, "private \(shy), typed \(words)")
            XCTAssertTrue(browser.tabs.contains { $0.id == empty.id })
            world.assertFieldAway()
        }
    }

    /// An empty tab behind, with words of its own, keeps them.
    func testSettingsLeavesTheWordsOfTabsBehind() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        let empty = browser.newTab()
        browser.typed = "violet fern"
        browser.select(world.home)
        browser.tuning = true
        XCTAssertNotEqual(browser.activeID, empty.id)
        browser.select(empty)
        XCTAssertEqual(browser.typed, "violet fern")
    }

    func testSettingsOpenedOverTheFieldLeavesThePage() throws {
        for raise in [World.pageAddress, World.newTab, World.tabSearch] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            raise(browser)
            browser.tuning = true
            let settings = try XCTUnwrap(browser.active)
            XCTAssertEqual(settings.page?.kind, .settings)
            XCTAssertEqual(browser.tabs.count, 2)
            XCTAssertEqual(world.home.address, World.page)
            world.assertFieldAway()
            // Again, from another tab: the same one.
            browser.select(world.home)
            raise(browser)
            browser.tuning = true
            XCTAssertEqual(browser.activeID, settings.id)
            XCTAssertEqual(browser.tabs.count, 2)
            world.assertFieldAway()
        }
    }

    /// ⌘, pressed over words in ⌘T: they were no command, and wait.
    func testWordsInTheNewTabFieldWaitWhileSettingsOpens() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        World.newTab(browser)
        browser.tuning = true
        browser.select(world.home)
        browser.launch()
        XCTAssertEqual(browser.typed, "violet fern")
    }

    func testAPrivateWindowsSettingsOpenInARegularOne() throws {
        let world = try World()
        defer { world.close() }
        let secret = world.openPrivateWindow()
        let empty = try XCTUnwrap(secret.active)
        secret.typed = "violet fern"
        secret.tuning = true
        XCTAssertEqual(secret.tabs.map(\.id), [empty.id])
        XCTAssertNil(empty.page)
        XCTAssertEqual(secret.typed, "violet fern")
        let shown = Browsers.all.filter { $0.pageTab(.settings) != nil }
        XCTAssertEqual(shown.count, 1)
        XCTAssertEqual(shown.first?.privateWindow, false)
        XCTAssertEqual(shown.first?.profileID, secret.profileID)
        XCTAssertEqual(shown.first?.typed, "")
    }

    // MARK: - commands

    func testCommandsRunFromAPrivatePage() throws {
        let cases: [(words: String, shy: Bool, kind: InternalPage.Kind?)] = [
            ("settings", false, .settings),
            ("history", false, .history),
            ("bookmarks", false, .bookmarks),
            ("new tab", true, nil),
            ("new private tab", true, nil),
        ]
        for (words, shy, kind) in cases {
            for clicked in [false, true] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                let page = world.privatePage()
                browser.launch()
                browser.typed = words
                let row = try XCTUnwrap(browser.offers.first)
                XCTAssertTrue(row.kind.isCommand, words)
                clicked ? browser.take(row) : browser.submit()
                let front = try XCTUnwrap(browser.active)
                XCTAssertNotEqual(front.id, page.id, words)
                XCTAssertEqual(front.shy, shy, words)
                XCTAssertEqual(front.page?.kind, kind, words)
                XCTAssertEqual(browser.typed, "", words)
                XCTAssertFalse(browser.editing, words)
                XCTAssertFalse(browser.launching, words)
                XCTAssertEqual(page.address, World.page, words)
            }
        }
    }

    func testTheNewTabCommandIsPrivateWhenNewTabsAre() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.set(\.newTabsArePrivate, true)
        browser.edit()
        browser.typed = "new tab"
        browser.submit()
        XCTAssertEqual(browser.active?.shy, true)
        XCTAssertEqual(browser.active?.isBlank, true)
        XCTAssertEqual(browser.typed, "")
    }

    /// What the command opens goes beside the empty tab it was typed on.
    func testACommandTypedOnAnEmptyTabLeavesTheTab() throws {
        for (words, kind) in World.commands {
            for way in World.Way.allCases {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                let empty = browser.newTab()
                browser.typed = words
                guard way.run(browser) else {
                    continue
                }
                let message = "\(words), \(way)"
                XCTAssertNotEqual(browser.activeID, empty.id, message)
                XCTAssertEqual(browser.active?.page?.kind, kind, message)
                XCTAssertEqual(browser.tabs.count, 3, message)
                XCTAssertTrue(empty.isBlank, message)
                world.assertFieldAway(message, blank: kind == nil)
            }
        }
    }

    func testACommandTypedInTheNewTabFieldLeavesThePage() throws {
        for (words, kind) in World.commands {
            for way in World.Way.allCases {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                browser.launch()
                browser.typed = words
                guard way.run(browser) else {
                    continue
                }
                let message = "\(words), \(way)"
                XCTAssertEqual(browser.active?.page?.kind, kind, message)
                XCTAssertEqual(browser.tabs.count, 2, message)
                XCTAssertEqual(world.home.address, World.page, message)
                world.assertFieldAway(message, blank: kind == nil)
            }
        }
    }

    func testD05ACommandIsNoNewTabDraft() throws {
        for (words, _) in World.commands {
            for way in World.Way.allCases {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                browser.launch()
                browser.typed = words
                guard way.run(browser) else {
                    continue
                }
                browser.select(world.home)
                browser.launch()
                XCTAssertTrue(browser.launching)
                XCTAssertEqual(browser.typed, "", "\(words), \(way)")
            }
        }
    }

    func testD05ACommandIsNoTabDraft() throws {
        for (words, _) in World.commands {
            for way in World.Way.allCases {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                let empty = browser.newTab()
                browser.typed = "older words"
                browser.select(world.home)
                browser.select(empty)
                browser.typed = words
                guard way.run(browser) else {
                    continue
                }
                let message = "\(words), \(way)"
                XCTAssertNotEqual(browser.activeID, empty.id, message)
                XCTAssertEqual(empty.draft, "", message)
                browser.select(empty)
                XCTAssertEqual(browser.typed, "", message)
            }
        }
    }

    /// "next tab" uses up its own words, not those waiting where it goes.
    func testACommandLeavesTheWordsWaitingInTheTabItGoesTo() throws {
        for fromAnEmptyTab in [false, true] {
            for way in World.Way.allCases {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                world.set(\.newTabEveryTime, true)
                if fromAnEmptyTab {
                    browser.newTab()
                }
                let from = try XCTUnwrap(browser.active)
                let waiting = browser.newTab()
                browser.typed = "waiting words"
                browser.select(from)
                if !fromAnEmptyTab {
                    browser.launch()
                }
                browser.typed = "next tab"
                browser.picked = browser.offers.firstIndex { $0.kind == .command(.menu("tabs.next")) }
                XCTAssertNotNil(browser.picked)
                guard way.run(browser) else {
                    continue
                }
                XCTAssertEqual(browser.activeID, waiting.id, "\(way)")
                XCTAssertEqual(browser.typed, "waiting words", "\(way)")
                browser.select(from)
                XCTAssertEqual(from.draft, "", "\(way)")
                browser.select(waiting)
                XCTAssertEqual(browser.typed, "waiting words", "\(way)")
            }
        }
    }

    /// A command that goes nowhere empties the field, older words included.
    func testACommandOnAnEmptyTabBringsBackNoOlderWords() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        let empty = browser.newTab()
        browser.typed = "older words"
        browser.select(world.home)
        browser.select(empty)
        browser.typed = "toggle sidebar"
        browser.submit()
        browser.toggleSidebar()
        XCTAssertEqual(browser.activeID, empty.id)
        XCTAssertEqual(browser.typed, "")
    }

    /// Settings opens in a regular window, and the address is used up here.
    func testD05APagesAddressDoesNotStayInThePrivateWindow() throws {
        for blank in [true, false] {
            for aside in [false, true] {
                let world = try World()
                defer { world.close() }
                let secret = world.openPrivateWindow()
                let tab = try XCTUnwrap(secret.active)
                if !blank {
                    tab.restore(url: World.page, title: "Private")
                    secret.launch()
                    XCTAssertTrue(secret.launching)
                }
                secret.typed = "search://settings"
                secret.submit(aside: aside)
                let message = "empty \(blank), ⌘ \(aside)"
                XCTAssertTrue(Browsers.all.contains { $0.pageTab(.settings) != nil }, message)
                XCTAssertEqual(secret.typed, "", message)
                XCTAssertFalse(secret.launching, message)
                secret.launch()
                XCTAssertEqual(secret.typed, "", message)
            }
        }
    }

    /// The menu's New Tab, run from the list: ⌘T carries typed words along,
    /// but these were the command's.
    func testD05TheMenusNewTabCarriesNoCommandAlong() throws {
        for separate in [false, true] {
            let world = try World()
            defer { world.close() }
            let browser = world.browser
            world.set(\.newTabsArePrivate, true)
            world.set(\.privateTabsInSeparateWindow, separate)
            browser.newTab()
            browser.typed = "new tab"
            browser.take(.command(.menu("file.newTab")))
            let made = try XCTUnwrap((separate ? world.privateWindow : browser)?.active)
            XCTAssertTrue(made.shy)
            XCTAssertEqual(made.draft, "", "separate \(separate)")
            XCTAssertEqual(world.privateWindow?.typed ?? "", "", "separate \(separate)")
        }
    }

    // MARK: - ⇧⌘B

    func testOnlyAWebAddressInTheNewTabFieldIsBookmarked() throws {
        let typed = "http://127.0.0.1:9/typed"
        let cases: [(raise: (Browser) -> Void, words: String, kept: String)] = [
            (World.newTab, typed, typed),
            (World.newTab, "violet fern", World.page.absoluteString),
            (World.newTab, "search://settings", World.page.absoluteString),
            (World.newTab, "file:///tmp/violet", World.page.absoluteString),
            (World.pageAddress, typed, World.page.absoluteString),
            (World.tabSearch, typed, World.page.absoluteString),
        ]
        for (index, (raise, words, kept)) in cases.enumerated() {
            for shy in [false, true] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                let page = shy ? world.privatePage() : world.home
                raise(browser)
                browser.typed = words
                browser.bookmarkCurrent()
                let message = "case \(index), private \(shy)"
                XCTAssertEqual(world.bookmarked, [kept], message)
                XCTAssertEqual(browser.activeID, page.id, message)
                XCTAssertEqual(page.address, World.page, message)
                if kept == typed {
                    world.assertFieldAway(message)
                    browser.launch()
                    XCTAssertEqual(browser.typed, "", "an address kept is not a draft, \(message)")
                } else {
                    XCTAssertEqual(browser.typed, words, message)
                    XCTAssertTrue(browser.editing, message)
                }
            }
        }
    }

    func testAnAddressOnAnEmptyTabIsNotBookmarked() throws {
        let world = try World()
        defer { world.close() }
        world.browser.newTab()
        world.browser.typed = "http://127.0.0.1:9/typed"
        world.browser.bookmarkCurrent()
        XCTAssertEqual(world.bookmarked, [])
        XCTAssertEqual(world.browser.typed, "http://127.0.0.1:9/typed")
    }

    // MARK: - a name and password in an address

    func testTheFieldNeverShowsANameOrPassword() async throws {
        let signed = [
            ("http://ada:hunter2@127.0.0.1:9/in?q=1#top", "http://127.0.0.1:9/in?q=1#top"),
            ("http://ada@127.0.0.1:9/in", "http://127.0.0.1:9/in"),
        ]
        for (address, shown) in signed {
            for raise in [
                { $0.edit() },
                { $0.edit(inAddressLine: true) },
                { $0.edit(floating: true) },
            ] as [(Browser) -> Void] {
                let world = try World()
                defer { world.close() }
                let browser = world.browser
                world.home.restore(url: try XCTUnwrap(URL(string: address)), title: "Signed in")
                raise(browser)
                XCTAssertEqual(browser.typed, shown)
                XCTAssertFalse(browser.completed.contains("ada"))
                XCTAssertFalse(browser.offers.contains { $0.key.contains("ada") || $0.title.contains("ada") })
                // The page's address, which nobody typed, is not carried on.
                browser.launch()
                XCTAssertEqual(browser.typed, "")
                browser.dismiss()
                raise(browser)
                browser.summon()
                XCTAssertEqual(browser.typed, "")
                try await world.assertSent([])
            }
        }
    }

    func testAPeeksNameAndPasswordAreNotShown() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        browser.peek(try XCTUnwrap(URL(string: "http://ada:hunter2@127.0.0.1:9/peeked")), from: world.home)
        XCTAssertTrue(browser.peekInFront)
        browser.edit()
        XCTAssertTrue(browser.editingPeek)
        XCTAssertEqual(browser.typed, "http://127.0.0.1:9/peeked")
    }

    /// ⌘K names a page by its title, and one without by its address.
    func testTabSearchDoesNotShowANameOrPassword() throws {
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.home.restore(url: try XCTUnwrap(URL(string: "http://ada:hunter2@127.0.0.1:9/in")), title: "")
        browser.newTab()
        browser.summon()
        let row = try XCTUnwrap(browser.offers.first { $0.tab == world.home.id })
        for text in [row.key, row.title, browser.completed] {
            XCTAssertFalse(text.contains("ada") || text.contains("hunter2"), text)
        }
    }

    func testCopyingTheAddressLeavesOutTheNameAndPassword() throws {
        try XCTSkipUnless(InternationalDomain.canCheckDisplay)
        let world = try World()
        defer { world.close() }
        let browser = world.browser
        world.home.restore(
            url: try XCTUnwrap(URL(string: "http://ada:hunter2@xn--wgv71a119e.test:9/a?q=1")),
            title: "Signed in"
        )
        func copied(_ text: String) -> String? {
            browser.copiedFieldAddress(text, selection: NSRange(location: 0, length: text.utf16.count))
        }
        browser.edit()
        let shown = browser.typed
        XCTAssertEqual(shown, "http://日本語.test:9/a?q=1")
        XCTAssertEqual(copied(shown), "http://xn--wgv71a119e.test:9/a?q=1")
        XCTAssertNil(copied(shown + "2"), "text of your own is copied as it is")
        browser.launch()
        XCTAssertNil(copied(shown), "⌘T's field holds no page's address")
        browser.dismiss()
        browser.summon()
        XCTAssertNil(copied(shown), "nor does ⌘K's")
        browser.dismiss()
        XCTAssertNil(copied(shown), "nor a field put away")
    }

    func testAnAddressWithANameAndPasswordIsNotSent() async throws {
        let world = try World()
        defer { world.close() }
        for words in ["http://ada:hunter2@127.0.0.1:9/in", "ada:hunter2@fresh.example", "ada@fresh.example/in"] {
            for raise in [World.pageAddress, World.newTab] {
                raise(world.browser)
                world.browser.typed = words
                try await world.assertSent([], words)
                world.browser.typed = ""
                world.browser.dismiss()
            }
        }
    }
}

/// A window of a profile made for the test, on one page, whose engine is a
/// server on this Mac. Nothing any page goes to answers.
@MainActor
private final class World {
    static let page = address("http://127.0.0.1:9/page")
    static let elsewhere = address("http://127.0.0.1:9/elsewhere")
    static let visited = address("http://127.0.0.1:9/visited")
    static let engine = SearchSite(name: "Main", host: "127.0.0.1", template: "http://127.0.0.1:9/main?q=%s")
    static let shortcut = "http://127.0.0.1:9/shortcut?q=%s"

    let browser: Browser
    let home: Search.Tab
    let space: UUID
    private let server: LocalPageServer
    private let profile: Profile
    private var restore: [() -> Void] = []
    private var others: [Browser] = []
    private var heard = 0

    init(_ pages: [String: LocalPageServer.Page] = [:]) throws {
        _ = NSApplication.shared
        server = try LocalPageServer(pages)
        profile = Profiles.shared.add(named: "Privacy fixture")
        browser = Browser(record: WindowRecord(space: profile.home))
        browser.welcoming = false
        browser.newsShowing = false
        home = browser.leaveOnePage(at: Self.page)
        space = browser.spaceID
        for key in ["suggest.testURL", "space.current", "settings.page"] {
            let saved = Store.settings.object(forKey: key)
            restore.append { Store.settings.set(saved, forKey: key) }
        }
        Store.settings.set(server.url("/").absoluteString + "%s", forKey: "suggest.testURL")
        set(\.engine, .custom)
        set(\.customEngine, Self.engine.template)
        set(\.engineSuggests, true)
        set(\.keywords, [])
        set(\.floatingNewTab, true)
        set(\.newTabsArePrivate, false)
        set(\.privateTabsInSeparateWindow, false)
        set(\.usesSpaces, true)
        set(\.commandBar, true)
        set(\.recentInNewTab, false)
        set(\.returnTakesTop, false)
        set(\.arcTabPopup, false)
        set(\.addressLine, false)
        XCTAssertEqual(browser.profileID, profile.id)
    }

    /// A preference for this test alone.
    func set<Value>(_ path: ReferenceWritableKeyPath<Preferences, Value>, _ value: Value) {
        let prefs = Shared.prefs
        let saved = prefs[keyPath: path]
        restore.append { prefs[keyPath: path] = saved }
        prefs[keyPath: path] = value
    }

    func close() {
        for window in Browsers.all where window.profileID == profile.id && window !== browser {
            window.closeLeavingNoSession()
            Browsers.discard(window)
        }
        (others + [browser]).forEach { $0.closeLeavingNoSession() }
        Profiles.shared.delete(profile.id)
        restore.reversed().forEach { $0() }
        server.stop()
    }

    // MARK: - the field, with words in it

    static func pageAddress(_ browser: Browser) {
        browser.edit()
        browser.typed = "violet fern"
    }

    static func newTab(_ browser: Browser) {
        browser.launch()
        XCTAssertTrue(browser.launching)
        browser.typed = "violet fern"
    }

    static func tabSearch(_ browser: Browser) {
        browser.summon()
        browser.typed = "violet fern"
    }

    /// Commands, and Search's own pages by address, with the page each opens.
    static let commands: [(words: String, kind: InternalPage.Kind?)] = [
        ("settings", .settings),
        ("history", .history),
        ("bookmarks", .bookmarks),
        ("passwords", .passwords),
        ("new tab", nil),
        ("new private tab", nil),
        ("search://settings", .settings),
        ("search://history", .history),
    ]

    enum Way: CaseIterable {
        case plain, command, click

        /// False where the way isn't one: a click needs a command's row, and
        /// ⌘Return in ⌘T passes over the rows to search for the word.
        @MainActor
        func run(_ browser: Browser) -> Bool {
            let row = browser.offers.first { $0.kind.isCommand }
            switch self {
            case .plain:
                browser.submit()
            case .command:
                guard row == nil || !browser.launching else {
                    return false
                }
                browser.submit(aside: true)
            case .click:
                guard let row else {
                    return false
                }
                browser.take(row)
            }
            return true
        }
    }

    static func waitingDraft(_ browser: Browser) {
        newTab(browser)
        browser.dismiss()
    }

    // MARK: - tabs, spaces and windows

    func privatePage() -> Search.Tab {
        let tab = browser.newShyTab()
        tab.restore(url: Self.page, title: "Private")
        browser.select(tab)
        browser.dismiss()
        XCTAssertTrue(tab.shy)
        XCTAssertFalse(browser.fieldShowing)
        return tab
    }

    /// A private tab with the window to itself.
    func onlyPrivatePage(blank: Bool = false) -> Search.Tab {
        let tab = blank ? browser.newShyTab() : privatePage()
        browser.close(home)
        XCTAssertEqual(browser.tabs.map(\.id), [tab.id])
        XCTAssertEqual(browser.activeID, tab.id)
        return tab
    }

    /// Out of the window, which stays where it is: to another, or a new space.
    func moveAway(_ tab: Search.Tab, toSpace: Bool) {
        guard toSpace else {
            browser.moveToWindow(tab, anotherWindow())
            return
        }
        let away = Space(id: UUID(), name: "Away", colour: 1)
        browser.spaces.append(away)
        browser.move(tab, toSpace: away.id, follow: false)
    }

    func addSpace(at page: URL, sharesSignIns: Bool = true) {
        browser.addSpace(named: "Second", sharesSignIns: sharesSignIns)
        XCTAssertNotEqual(browser.spaceID, space)
        browser.active?.restore(url: page, title: "Elsewhere")
        browser.closeField()
        XCTAssertFalse(browser.fieldShowing)
    }

    func anotherWindow() -> Browser {
        let window = Browser(record: WindowRecord(space: profile.home))
        others.append(window)
        _ = window.leaveOnePage(at: Self.page)
        return window
    }

    var privateWindow: Browser? {
        Browsers.all.first { $0.privateWindow && $0.profileID == profile.id }
    }

    func openPrivateWindow() -> Browser {
        Browsers.privateWindow(profile: profile.id) { window in
            window.newShyTab()
            return window
        }
    }

    var bookmarked: [String] {
        browser.bookmarks.roots.compactMap(\.url)
    }

    // MARK: - what is seen from outside

    /// The questions the server has had since this was last asked, once a
    /// question waiting to be sent would have been.
    func assertSent(
        _ expected: [String],
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        try await Task.sleep(for: .milliseconds(expected.isEmpty ? 250 : 200))
        for _ in 0..<50 where server.requests.count < heard + expected.count {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(Array(server.requests.dropFirst(heard)), expected, message, file: file, line: line)
        heard = server.requests.count
    }

    /// An empty tab in front always shows its own field.
    func assertFieldAway(
        _ message: String = "",
        blank: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(browser.editing, message, file: file, line: line)
        XCTAssertFalse(browser.launching, message, file: file, line: line)
        XCTAssertEqual(browser.fieldShowing, blank, message, file: file, line: line)
        XCTAssertEqual(browser.typed, "", message, file: file, line: line)
    }

    private static func address(_ text: String) -> URL {
        URL(string: text) ?? URL(fileURLWithPath: "/")
    }
}

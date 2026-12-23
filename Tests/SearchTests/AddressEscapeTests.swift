import AppKit
import XCTest
@testable import Search

/// What Escape and ⌘W put away while the address field is up, one press at a
/// time and in which order, pressed in a real window kept off the screen.
@MainActor
final class AddressEscapeTests: AddressFieldCase {
    // MARK: - Escape over a page

    /// The row picked goes first, with the words left to go on typing, and
    /// the next press puts the field away. The page is never touched.
    func testEscapeLetsGoOfTheRowThenPutsTheFieldAway() async throws {
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }] {
            let field = try await window()
            field.addPage("other")
            raise(field.browser)
            field.browser.typed = "otters"
            field.browser.walk(1)
            XCTAssertNotNil(field.browser.picked)

            XCTAssertTrue(try field.escape())
            XCTAssertNil(field.browser.picked)
            XCTAssertTrue(field.browser.editing)
            XCTAssertEqual(field.browser.typed, "otters")

            XCTAssertTrue(try field.escape())
            field.assertClosed()
            XCTAssertEqual(field.row, ["home", "other"])
            XCTAssertEqual(field.browser.activeID, field.home.id)
        }
    }

    /// ⌘K always has a row picked, so it takes two presses, and its words go.
    func testEscapeInTabSearch() async throws {
        let field = try await window()
        field.addPage("other")
        field.browser.summon()
        field.browser.typed = "oth"
        XCTAssertEqual(field.browser.picked, 0)

        XCTAssertTrue(try field.escape())
        XCTAssertNil(field.browser.picked)
        XCTAssertTrue(field.browser.summoning)
        XCTAssertEqual(field.browser.typed, "oth")

        XCTAssertTrue(try field.escape())
        field.assertClosed()
        field.browser.launch()
        XCTAssertEqual(field.browser.typed, "", "⌘K's words were for finding a tab")
    }

    /// ⌘T's Open Blank Tab is picked by itself: it costs no press of its own.
    func testEscapePutsAnEmptyNewTabFieldAwayAtOnce() async throws {
        let field = try await window()
        field.browser.launch()
        XCTAssertTrue(field.browser.blankTabPickedByDefault)
        XCTAssertTrue(try field.escape())
        field.assertClosed()
        XCTAssertEqual(field.row, ["home"])
    }

    func testTheNextNewTabFieldHasTheWordsEscapePutAway() async throws {
        let field = try await window()
        field.browser.launch()
        field.browser.typed = "half typed"
        XCTAssertTrue(try field.escape())
        field.assertClosed()
        field.browser.launch()
        XCTAssertEqual(field.browser.typed, "half typed")
    }

    /// With no field and nothing else up, Escape is the page's.
    func testEscapeWithNothingUpIsLeftToThePage() async throws {
        let field = try await window()
        XCTAssertFalse(try field.escape())
        XCTAssertEqual(field.row, ["home"])
    }

    /// What is drawn over the field, or before it, goes first.
    func testEscapePutsPanelsAndTheFindBarAwayBeforeTheField() async throws {
        let field = try await window()
        field.browser.finding = true
        field.browser.edit()
        field.browser.newsShowing = true

        XCTAssertTrue(try field.escape())
        XCTAssertFalse(field.browser.newsShowing)
        XCTAssertTrue(field.browser.finding)
        XCTAssertTrue(field.browser.editing)

        XCTAssertTrue(try field.escape())
        XCTAssertFalse(field.browser.finding)
        XCTAssertTrue(field.browser.editing)

        XCTAssertTrue(try field.escape())
        field.assertClosed()
    }

    // MARK: - Escape with a site in the field

    /// The site goes and the words stay, then the field goes.
    func testEscapeTakesTheSiteOutOfThePageAddressFirst() async throws {
        let field = try await window()
        field.browser.edit()
        field.browser.typed = ""
        field.browser.siteChip = AddressFieldWindow.site
        field.browser.typed = "otters"
        XCTAssertNil(field.browser.picked)

        XCTAssertTrue(try field.escape())
        XCTAssertNil(field.browser.siteChip)
        XCTAssertTrue(field.browser.editing)
        XCTAssertEqual(field.browser.typed, "otters")

        XCTAssertTrue(try field.escape())
        field.assertClosed()
    }

    /// ⌘T's field goes whole. Its words wait for the next ⌘T, its site doesn't.
    func testEscapePutsTheNewTabFieldAwayWithItsSite() async throws {
        let field = try await window()
        field.browser.launch()
        field.browser.typed = ""
        field.browser.siteChip = AddressFieldWindow.site
        field.browser.typed = "otters"
        XCTAssertNil(field.browser.picked)

        XCTAssertTrue(try field.escape())
        field.assertClosed()
        field.browser.launch()
        XCTAssertEqual(field.browser.typed, "otters")
        XCTAssertNil(field.browser.siteChip)
    }

    // MARK: - Escape on an empty tab

    /// The words and the site in one press, the tab only on the next, back to
    /// the tab looked at last rather than the one beside it.
    func testEscapeEmptiesAnEmptyTabThenClosesIt() async throws {
        let field = try await window()
        let last = field.addPage("last")
        field.addPage("beside")
        field.browser.select(last)
        let blank = field.browser.newTab()
        // Left with words and come back to, so the tab has them too.
        field.browser.typed = "otters"
        field.browser.select(last)
        field.browser.select(blank)
        XCTAssertEqual(blank.draft, "otters")
        field.browser.siteChip = AddressFieldWindow.site

        XCTAssertTrue(try field.escape())
        XCTAssertEqual(field.browser.typed, "")
        XCTAssertNil(field.browser.siteChip)
        XCTAssertEqual(blank.draft, "")
        XCTAssertEqual(field.browser.activeID, blank.id)

        XCTAssertTrue(try field.escape())
        XCTAssertEqual(field.browser.activeID, last.id)
        XCTAssertFalse(field.browser.tabs.contains { $0 === blank })
        field.assertClosed()
    }

    func testEscapeLeavesTheOnlyTab() async throws {
        let field = try await window()
        let blank = field.browser.newTab()
        field.browser.close(field.home)
        XCTAssertFalse(try field.escape())
        XCTAssertEqual(field.browser.tabs.map(\.id), [blank.id])
        XCTAssertTrue(field.browser.fieldShowing)
    }

    /// The empty half of a pair goes as an empty tab does: its words, then it.
    /// The page it was beside is left alone.
    func testEscapeEmptiesAnEmptyHalfThenClosesIt() async throws {
        let field = try await window()
        field.addPage("other")
        field.browser.startSplit()
        field.browser.typed = "otters"

        XCTAssertTrue(try field.escape())
        XCTAssertEqual(field.browser.typed, "")
        XCTAssertNotNil(field.browser.activeSplit)

        XCTAssertTrue(try field.escape())
        XCTAssertNil(field.browser.activeSplit)
        XCTAssertEqual(field.browser.activeID, field.home.id)
        XCTAssertEqual(field.row, ["home", "other"])
        field.assertClosed()
    }

    /// A site tile that has the keys keeps Escape, though the tab is empty.
    func testEscapeIsTheTilesWhileTheyHaveTheKeys() async throws {
        let field = try await window()
        field.browser.newTab()
        field.browser.tilesHaveFocus = true
        XCTAssertFalse(try field.escape())
        XCTAssertEqual(field.row.count, 2)
        field.browser.tilesHaveFocus = false
        XCTAssertTrue(try field.escape())
        XCTAssertEqual(field.row, ["home"])
    }

    // MARK: - Escape over a peek

    /// The row, then the field, then the peek.
    func testEscapeOverAPeekGoesOneStepAtATime() async throws {
        let field = try await window()
        field.browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        field.browser.edit()
        field.browser.typed = "otters"
        field.browser.walk(1)

        XCTAssertTrue(try field.escape())
        XCTAssertNil(field.browser.picked)
        XCTAssertTrue(field.browser.editing)
        XCTAssertTrue(try field.escape())
        field.assertClosed()
        XCTAssertTrue(field.browser.peekInFront)
        XCTAssertTrue(try field.escape())
        XCTAssertFalse(field.browser.peekInFront)
        XCTAssertEqual(field.row, ["home"])
    }

    // MARK: - ⌘W

    /// One press puts the field away, whichever key raised it and whatever is
    /// in it, a row picked included. The page stays until the next.
    func testCommandWPutsTheFieldAwayBeforeThePage() async throws {
        let walk = { (browser: Browser) in
            browser.summon()
            browser.stepSummon()
            XCTAssertTrue(browser.cycling)
        }
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }, walk] {
            let field = try await window()
            let other = field.addPage("other")
            raise(field.browser)
            field.browser.typed = "otters"
            field.browser.walk(1)
            XCTAssertTrue(try field.commandW())
            field.assertClosed()
            XCTAssertFalse(field.browser.cycling)
            XCTAssertEqual(field.row, ["home", "other"])

            XCTAssertTrue(try field.commandW())
            XCTAssertEqual(field.browser.tabs.map(\.id), [other.id])
        }
    }

    /// Unlike Escape, the site doesn't cost a press.
    func testCommandWPutsTheFieldAwayWithItsSite() async throws {
        let field = try await window()
        field.browser.edit()
        field.browser.siteChip = AddressFieldWindow.site
        XCTAssertTrue(try field.commandW())
        field.assertClosed()
        XCTAssertEqual(field.row, ["home"])
    }

    /// Only ⌘T's words are kept, for the next ⌘T.
    func testCommandWKeepsOnlyTheNewTabFieldsWords() async throws {
        for (raise, kept) in [({ (b: Browser) in b.launch() }, "otters"), ({ $0.edit() }, ""), ({ $0.summon() }, "")] {
            let field = try await window()
            raise(field.browser)
            field.browser.typed = "otters"
            XCTAssertTrue(try field.commandW())
            field.browser.launch()
            XCTAssertEqual(field.browser.typed, kept)
        }
    }

    /// ⌘W closes the tab under the address field: under ⌘L and ⌘K, but ⌘T's
    /// field is a tab that doesn't exist yet, and goes alone.
    func testCommandWClosingTheTabUnderTheField() async throws {
        for (raise, left) in [({ (b: Browser) in b.edit() }, 1), ({ $0.summon() }, 1), ({ $0.launch() }, 2)] {
            let field = try await window()
            field.browser.prefs.closeUnderField = true
            field.addPage("other")
            raise(field.browser)
            XCTAssertTrue(try field.commandW())
            field.assertClosed()
            XCTAssertEqual(field.browser.tabs.count, left)
        }
    }

    /// An empty tab's field is the tab: it goes at once, words and all.
    func testCommandWClosesAnEmptyTabWithWordsInIt() async throws {
        let field = try await window()
        field.browser.newTab()
        field.browser.typed = "otters"
        XCTAssertTrue(try field.commandW())
        XCTAssertEqual(field.row, ["home"])
        field.assertClosed()
    }

    func testCommandWClosesAnEmptyHalfAndLeavesThePage() async throws {
        let field = try await window()
        field.browser.startSplit()
        field.browser.typed = "otters"
        XCTAssertTrue(try field.commandW())
        XCTAssertNil(field.browser.activeSplit)
        XCTAssertEqual(field.browser.activeID, field.home.id)
        XCTAssertEqual(field.row, ["home"])
        field.assertClosed()
    }

    /// The field, then the peek, then the page.
    func testCommandWOverAPeek() async throws {
        let field = try await window()
        field.addPage("other")
        field.browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        field.browser.edit()
        XCTAssertTrue(try field.commandW())
        field.assertClosed()
        XCTAssertTrue(field.browser.peekInFront)
        XCTAssertTrue(try field.commandW())
        XCTAssertFalse(field.browser.peekInFront)
        XCTAssertEqual(field.row, ["home", "other"])
        XCTAssertTrue(try field.commandW())
        XCTAssertEqual(field.row, ["other"])
    }

    /// The field, then a panel over the page, then the page. Escape takes the
    /// panel first.
    func testCommandWPutsTheFieldAwayBeforeAPanel() async throws {
        let field = try await window()
        field.browser.edit()
        field.browser.newsShowing = true
        XCTAssertTrue(try field.commandW())
        XCTAssertFalse(field.browser.editing)
        XCTAssertTrue(field.browser.newsShowing)
        XCTAssertTrue(try field.commandW())
        XCTAssertFalse(field.browser.newsShowing)
        XCTAssertEqual(field.row, ["home"])
    }

    // MARK: - a site put in and taken out with the keys

    /// "red", Tab: Reddit, with what named it let go.
    func testTabPutsTheOfferedSiteInTheField() async throws {
        for raise in [{ (b: Browser) in b.edit() }, { $0.launch() }, { $0.newTab() }] {
            let field = try await window()
            raise(field.browser)
            field.browser.typed = "red"
            XCTAssertEqual(field.browser.siteOffer?.name, "Reddit")

            XCTAssertTrue(try field.press("\t", code: 48))
            XCTAssertEqual(field.browser.siteChip?.name, "Reddit")
            XCTAssertNil(field.browser.siteOffer)
            XCTAssertEqual(field.browser.typed, "")
            XCTAssertTrue(field.browser.fieldShowing)

            // Where Return would go, without going to the real site.
            XCTAssertEqual(
                field.browser.destination(for: "otters", site: field.browser.siteChip)?.absoluteString,
                "https://www.reddit.com/search/?q=otters"
            )
        }
    }

    /// ⇧Tab walks the list, and with no site offered so does Tab.
    func testTheOtherTabsLeaveTheWordsAlone() async throws {
        let field = try await window()
        field.browser.edit()
        field.browser.typed = "red"
        XCTAssertTrue(try field.press("\u{19}", code: 48, .shift))
        XCTAssertNil(field.browser.siteChip)
        XCTAssertEqual(field.browser.typed, "red")

        field.browser.prefs.searchesSites = false
        field.browser.typed = "redd"
        XCTAssertFalse(field.browser.lockSiteOffer())
        XCTAssertNil(field.browser.siteChip)
        XCTAssertEqual(field.browser.typed, "redd")
    }

    /// ⌘K finds open tabs and offers no site.
    func testTabSearchOffersNoSite() async throws {
        let field = try await window()
        field.addPage("reddish")
        field.browser.summon()
        field.browser.typed = "red"
        XCTAssertNil(field.browser.siteOffer)
        XCTAssertTrue(try field.press("\t", code: 48))
        XCTAssertNil(field.browser.siteChip)
        XCTAssertEqual(field.browser.typed, "red")
    }

    /// ⌫ takes a letter while there is one, then the site. The field stays.
    func testDeleteTakesTheSiteOutOnlyOnceTheWordsAreGone() async throws {
        let field = try await window()
        field.browser.edit()
        try await field.waitForFieldToSettle()
        field.browser.typed = ""
        field.browser.siteChip = AddressFieldWindow.site
        try await field.wait("the field is empty") { field.focusedField?.stringValue.isEmpty == true }

        try field.type("o", code: 31)
        XCTAssertEqual(field.browser.typed, "o")

        try field.type("\u{7f}", code: 51)
        XCTAssertEqual(field.browser.typed, "")
        XCTAssertNotNil(field.browser.siteChip, "the letter only")

        try field.type("\u{7f}", code: 51)
        XCTAssertNil(field.browser.siteChip)
        XCTAssertTrue(field.browser.editing)
    }
}

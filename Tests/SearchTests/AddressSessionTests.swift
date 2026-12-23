import XCTest
@testable import Search

/// A window's address field on its own: no window, no tab, and the rows handed
/// to it by the test.
@MainActor
final class AddressSessionTests: XCTestCase {
    private let site = SearchSite(name: "Site", host: "site.example", template: "https://site.example/?q=%s")
    private var heard: [AddressSession.Change] = []
    /// What the field held as each change was heard.
    private var held: [String] = []

    private func makeSession() -> AddressSession {
        var made: AddressSession?
        let session = AddressSession { [unowned self] change in
            heard.append(change)
            held.append(made.map { "\($0.mode.isOpen) \($0.typed) \($0.site?.name ?? "-")" } ?? "")
        }
        made = session
        addTeardownBlock { @MainActor in made = nil }
        return session
    }

    private func row(_ key: String) throws -> Suggestion {
        try Suggestion(key: key, title: "", url: XCTUnwrap(URL(string: "https://\(key).example")), kind: .known)
    }

    // MARK: - what the window hears

    /// The window works the rows out once, with the mode and the words in place.
    func testOpeningAModeWithItsWordsAsksForRowsOnce() {
        let modes = [AddressMode.pageAddress(), .newTab(group: UUID()), .tabSearch()]
        for mode in modes {
            let session = makeSession()
            (heard, held) = ([], [])
            session.open(mode, typed: "otters")
            XCTAssertEqual(session.mode, mode)
            XCTAssertEqual(heard, [.words], "\(mode)")
            XCTAssertEqual(held, ["true otters -"], "\(mode)")
        }
    }

    /// Other rows may answer the same words by now, as after ⌘K over ⌘L.
    func testTheSameWordsAreHeardAgain() {
        let session = makeSession()
        session.type("otters")
        session.type("otters")
        XCTAssertEqual(heard, [.words, .words])
    }

    func testASiteIsHeardWhenItChanges() {
        let session = makeSession()
        session.setSite(site)
        session.setSite(site)
        session.setSite(nil)
        session.setSite(nil)
        XCTAssertEqual(heard, [.site, .site])
        XCTAssertEqual(held, ["false  Site", "false  -"])
    }

    /// The words are the window's to clear: an empty tab's may take their place.
    func testClosingTakesTheSiteAndLeavesTheWords() {
        let session = makeSession()
        session.open(.pageAddress(), typed: "otters")
        session.setSite(site)
        (heard, held) = ([], [])
        session.close()
        XCTAssertEqual(session.mode, .closed)
        XCTAssertEqual(heard, [.site])
        XCTAssertEqual(held, ["false otters -"])
        session.close()
        XCTAssertEqual(heard, [.site], "closed already")
    }

    func testRowsAndTheModeAloneAreNotHeard() throws {
        let session = makeSession()
        session.open(.tabSearch(), typed: "")
        heard = []
        let otters = try row("otters")
        session.updateRows { $0.offers = [otters] }
        session.pick(0)
        session.walkTabSearch()
        XCTAssertTrue(session.letGoOfCommand())
        session.endTabSearch()
        XCTAssertEqual(heard, [])
    }

    // MARK: - the mode

    func testTabSearchEndsForThePageAndNothingElseDoes() {
        let session = makeSession()
        session.open(.tabSearch(), typed: "otters")
        session.endTabSearch()
        XCTAssertEqual(session.mode, .pageAddress())
        XCTAssertEqual(session.typed, "otters")
        for mode in [AddressMode.closed, .newTab(group: UUID())] {
            session.open(mode, typed: "")
            session.endTabSearch()
            XCTAssertEqual(session.mode, mode)
        }
    }

    func testOnlyANewTabJoinsAGroup() {
        let session = makeSession()
        let group = UUID()
        session.open(.newTab(), typed: "otters")
        session.joinGroup(group)
        XCTAssertEqual(session.mode, .newTab(group: group))
        XCTAssertEqual(session.typed, "otters")
        for mode in [AddressMode.closed, .pageAddress(), .tabSearch()] {
            session.open(mode, typed: "")
            session.joinGroup(group)
            XCTAssertEqual(session.mode, mode)
        }
    }

    // MARK: - the rows

    /// The row and who picked it go together: walked to, it is the field's.
    func testWalkingToARowEndsThePickByTyping() throws {
        let session = makeSession()
        let rows = try [row("otters"), row("others")]
        session.updateRows {
            $0.offers = rows
            $0.pick(0, byTyping: true)
        }
        XCTAssertEqual(session.offers, rows)
        XCTAssertEqual(session.picked, 0)
        XCTAssertTrue(session.pickedByTyping)
        session.updateRows { $0.ending = ".example" }
        XCTAssertTrue(session.pickedByTyping, "the ending alone changed")
        session.pick(0)
        XCTAssertEqual(session.picked, 0)
        XCTAssertFalse(session.pickedByTyping)
        session.pick(nil)
        XCTAssertNil(session.picked)
        XCTAssertEqual(session.ending, ".example")
    }

    /// A view that reads one part isn't drawn again for another, nor for rows
    /// that came out the same.
    func testOnlyWhatChangedIsTold() throws {
        let session = makeSession()
        let rows = try [row("otters")]
        session.updateRows { $0.offers = rows }
        let told = expectation(description: "the rows changed")
        var early = true
        withObservationTracking {
            _ = (session.offers, session.typed)
        } onChange: {
            MainActor.assumeIsolated { XCTAssertFalse(early, "told of a part it doesn't read") }
            told.fulfill()
        }
        session.updateRows {
            $0.offers = rows
            $0.ending = ".example"
            $0.siteOffer = site
            $0.pick(0, byTyping: true)
        }
        early = false
        session.updateRows { $0.offers = [] }
        wait(for: [told], timeout: 0)
    }

    // MARK: - words kept for later

    private let regular = NewTabDrafts.Place(space: UUID(), isPrivate: false)
    private var secret: NewTabDrafts.Place {
        NewTabDrafts.Place(space: regular.space, isPrivate: true)
    }

    private func putAway(_ words: String, at place: NewTabDrafts.Place, in session: AddressSession) {
        session.open(.newTab(), typed: words)
        session.leaveNewTabDraft(at: place)
        session.close()
        session.type("")
    }

    /// The window hears of the words once, with the mode in place and the site
    /// of the field before gone.
    func testANewTabFieldHasTheWordsItWasPutAwayWith() {
        let session = makeSession()
        putAway("otters", at: regular, in: session)
        session.setSite(site)
        (heard, held) = ([], [])
        session.openNewTab(at: regular, carrying: nil)
        XCTAssertEqual(session.mode, .newTab())
        XCTAssertEqual(session.typed, "otters")
        XCTAssertNil(session.site)
        XCTAssertEqual(heard, [.site, .words])
        XCTAssertEqual(held.last, "true otters -")
        session.close()
        session.openNewTab(at: regular, carrying: nil)
        XCTAssertEqual(session.typed, "", "they waited once")
    }

    func testWordsCarriedAlongReplaceThoseWaiting() {
        let session = makeSession()
        putAway("otters", at: regular, in: session)
        session.openNewTab(at: regular, carrying: "badgers")
        XCTAssertEqual(session.typed, "badgers")
        session.close()
        session.openNewTab(at: regular, carrying: nil)
        XCTAssertEqual(session.typed, "")
    }

    /// Private words wait for a private field, and each space's for its own.
    func testWordsWaitWhereTheyWereTyped() {
        let session = makeSession()
        let elsewhere = NewTabDrafts.Place(space: UUID(), isPrivate: false)
        putAway("hidden", at: secret, in: session)
        XCTAssertEqual(session.takeNewTabDraft(at: regular), "")
        XCTAssertEqual(session.takeNewTabDraft(at: elsewhere), "")
        XCTAssertEqual(session.takeNewTabDraft(at: secret), "hidden")
        putAway("plain", at: regular, in: session)
        XCTAssertEqual(session.takeNewTabDraft(at: elsewhere), "")
        XCTAssertEqual(session.takeNewTabDraft(at: secret), "plain")
    }

    /// ⌘K's words were for finding a tab. The empty tab keeps what it had.
    func testTabSearchHasNoDraftForTheTab() {
        let session = makeSession()
        for mode in [AddressMode.closed, .pageAddress(), .newTab()] {
            session.open(mode, typed: "otters")
            XCTAssertEqual(session.draftForEmptyTab, "otters", "\(mode)")
        }
        session.open(.tabSearch(), typed: "otters")
        XCTAssertNil(session.draftForEmptyTab)
    }

    /// They stay in the field while what they asked for is done.
    func testWordsThatWereUsedAreNotKept() {
        let session = makeSession()
        session.open(.newTab(), typed: "settings")
        session.spendingWords {
            XCTAssertTrue(session.wordsSpent)
            XCTAssertEqual(session.typed, "settings")
            XCTAssertEqual(session.draftForEmptyTab, "")
            session.leaveNewTabDraft(at: regular)
        }
        XCTAssertFalse(session.wordsSpent)
        XCTAssertEqual(session.draftForEmptyTab, "settings")
        XCTAssertEqual(session.takeNewTabDraft(at: regular), "")
    }

    // MARK: - two windows

    func testWordsPutAwayStayInTheirSession() {
        let one = makeSession(), two = makeSession()
        putAway("mine", at: regular, in: one)
        two.openNewTab(at: regular, carrying: nil)
        XCTAssertEqual(two.typed, "")
        XCTAssertEqual(one.takeNewTabDraft(at: regular), "mine")
    }

    func testTwoSessionsShareNothing() throws {
        var others = 0
        let one = makeSession(), two = AddressSession { _ in others += 1 }
        two.open(.newTab(), typed: "theirs")
        others = 0
        let rows = try [row("otters")]
        one.open(.tabSearch(), typed: "mine")
        one.setSite(site)
        one.updateRows {
            $0.offers = rows
            $0.ending = ".example"
            $0.siteOffer = site
        }
        one.pick(0)
        XCTAssertEqual(two.mode, .newTab())
        XCTAssertEqual(two.typed, "theirs")
        XCTAssertNil(two.site)
        XCTAssertEqual(two.offers, [])
        XCTAssertNil(two.ending)
        XCTAssertNil(two.siteOffer)
        XCTAssertNil(two.picked)
        one.close()
        XCTAssertEqual(two.mode, .newTab())
        XCTAssertEqual(others, 0)
    }
}

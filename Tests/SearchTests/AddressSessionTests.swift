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
        session.search(on: site)
        session.search(on: site)
        session.search(on: nil)
        session.search(on: nil)
        XCTAssertEqual(heard, [.site, .site])
        XCTAssertEqual(held, ["false  Site", "false  -"])
    }

    /// The words are the window's to clear: an empty tab's may take their place.
    func testClosingTakesTheSiteAndLeavesTheWords() {
        let session = makeSession()
        session.open(.pageAddress(), typed: "otters")
        session.search(on: site)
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
    func testARowWalkedToIsNoLongerTypings() throws {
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

    // MARK: - two windows

    func testTwoSessionsShareNothing() throws {
        var others = 0
        let one = makeSession(), two = AddressSession { _ in others += 1 }
        two.open(.newTab(), typed: "theirs")
        others = 0
        let rows = try [row("otters")]
        one.open(.tabSearch(), typed: "mine")
        one.search(on: site)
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

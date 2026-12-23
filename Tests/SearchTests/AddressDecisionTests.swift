import XCTest
@testable import Search

/// Where Return, ⌘Return and ⇧⌘Return go, decided from values alone: no
/// window, no tab, nothing opened. What the window does with each answer is
/// in AddressSubmissionTests.
@MainActor
final class AddressDecisionTests: XCTestCase {
    private let fresh = AddressDecisionTests.address("https://fresh.example/story")
    private let visited = AddressDecisionTests.address("http://127.0.0.1:9/visited")
    private let site = SearchSite(name: "Site", host: "site.example", template: "http://127.0.0.1:9/site?q=%s")
    private let tab = UUID()

    // MARK: - which tab

    func testAnAddressGoesWhereTheFieldWasRaisedFor() {
        let group = UUID()
        let cases: [(String, AddressSubmission.Purpose, Bool, [AddressDecision.Place])] = [
            ("⌘L", .pageAddress, true, [.tabInFront, .besideTheTab(front: false), .besideTheTab(front: true)]),
            (
                "an empty tab",
                .pageAddress,
                false,
                [.tabInFront, .besideTheTab(front: false), .besideTheTab(front: true)]
            ),
            ("⌘T", .newTab(group: nil), true, [.newTab(group: nil), .newTab(group: nil), .newTab(group: nil)]),
            (
                "⌘T for a group",
                .newTab(group: group),
                true,
                [.newTab(group: group), .newTab(group: group), .newTab(group: group)]
            ),
            ("⌘K", .tabSearch, true, [.newTab(group: nil), .besideTheTab(front: false), .besideTheTab(front: true)]),
            (
                "⌘K on an empty tab",
                .tabSearch,
                false,
                [.tabInFront, .besideTheTab(front: false), .besideTheTab(front: true)]
            ),
        ]
        for (name, purpose, overPage, places) in cases {
            for (key, place) in zip([AddressSubmission.Key.plain, .command, .shiftCommand], places) {
                var field = submission("fresh.example/story", purpose)
                field.overPage = overPage
                XCTAssertEqual(field.decision(for: key), .open(fresh, place, .guessed), "\(name) \(key)")
            }
        }
    }

    /// Return and a pasted address change the peek. The others make a tab.
    func testAPeeksFieldChangesThePeek() {
        var field = submission("fresh.example/story")
        field.overPeek = true
        XCTAssertEqual(field.decision(for: .plain), .open(fresh, .peek, .guessed))
        XCTAssertEqual(field.decision(for: .command), .open(fresh, .besideTheTab(front: false), .guessed))
        XCTAssertEqual(field.decision(toOpen: visited), .open(visited, .peek, .typed))

        field.purpose = .tabSearch
        XCTAssertEqual(field.decision(for: .plain), .open(fresh, .newTab(group: nil), .guessed))
    }

    /// Paste and Go passes over all that is in the field.
    func testAnAddressGivenIsTypedAndGoesWhereReturnWould() {
        let group = UUID()
        for (purpose, place) in [
            (AddressSubmission.Purpose.pageAddress, AddressDecision.Place.tabInFront),
            (.newTab(group: group), .newTab(group: group)),
            (.tabSearch, .newTab(group: nil)),
        ] {
            var field = submission("otters", purpose)
            field.rows = [row(.command(.history))]
            field.picked = 0
            field.site = site
            XCTAssertEqual(field.decision(toOpen: visited), .open(visited, place, .typed), "\(purpose)")
        }
    }

    // MARK: - what is remembered

    func testOnlyAnAddressTypedWithoutItsSchemeIsAGuess() {
        for purpose in [AddressSubmission.Purpose.pageAddress, .newTab(group: nil)] {
            for key in [AddressSubmission.Key.plain, .command] {
                for (words, address, origin) in [
                    ("fresh.example/story", "https://fresh.example/story", AddressDecision.Origin.guessed),
                    ("https://fresh.example/story", "https://fresh.example/story", .typed),
                    ("red pandas", "http://127.0.0.1:9/main?q=red%20pandas", .chosen),
                ] {
                    let decision = submission(words, purpose).decision(for: key)
                    guard case .open(let url, _, let found) = decision else {
                        XCTFail("\(words): \(decision)")
                        continue
                    }
                    XCTAssertEqual(url.absoluteString, address, "\(purpose) \(key)")
                    XCTAssertEqual(found, origin, "\(purpose) \(key) \(words)")
                }
            }
        }
    }

    /// Finished in grey it is an address typed, at the row it was finished from.
    func testAnAddressFinishedInGreyIsNoGuess() {
        var field = submission("fresh.exa")
        field.ending = "mple/story"
        XCTAssertEqual(field.decision(for: .plain), .open(fresh, .tabInFront, .typed))

        let known = Self.address("https://www.fresh.example/story")
        field.rows = [Suggestion(key: "www.fresh.example/story", title: "", url: known, kind: .visited)]
        XCTAssertEqual(field.decision(for: .plain), .open(known, .tabInFront, .typed))
    }

    func testARowPickedIsChosenOverTheWords() {
        var field = submission("fresh.example")
        field.rows = [row(.search), Suggestion(key: "visited", title: "", url: visited, kind: .visited)]
        field.picked = 1
        XCTAssertEqual(field.decision(for: .plain), .open(visited, .tabInFront, .chosen))
        XCTAssertEqual(field.decision(for: .command), .open(visited, .besideTheTab(front: false), .chosen))
    }

    /// A row gone from under the pick leaves the words, remembered as a row is.
    func testARowNoLongerThereLeavesTheWords() {
        var field = submission("fresh.example/story")
        field.picked = 3
        XCTAssertEqual(field.decision(for: .plain), .open(fresh, .tabInFront, .chosen))
    }

    /// ⌘Return in ⌘T takes the words as they stand, no row and no ending.
    func testCommandReturnInTheNewTabFieldTakesTheWordsAlone() {
        var field = submission("fresh.example", .newTab(group: nil))
        field.rows = [row(.command(.history))]
        field.picked = 0
        field.ending = "/story"
        let alone = AddressDecision.open(Self.address("https://fresh.example"), .newTab(group: nil), .guessed)
        XCTAssertEqual(field.decision(for: .command), alone)
        XCTAssertEqual(field.decision(for: .shiftCommand), alone)
        XCTAssertEqual(field.decision(for: .plain), .run(.history))
    }

    // MARK: - a site in the field

    func testTheSiteInTheFieldGetsTheWords() {
        let search = Self.address("http://127.0.0.1:9/site?q=otters")
        for (purpose, key, place) in [
            (AddressSubmission.Purpose.pageAddress, AddressSubmission.Key.plain, AddressDecision.Place.tabInFront),
            (.pageAddress, .command, .besideTheTab(front: false)),
            (.newTab(group: nil), .plain, .newTab(group: nil)),
            (.newTab(group: nil), .command, .newTab(group: nil)),
            (.newTab(group: nil), .shiftCommand, .besideTheTab(front: true)),
        ] {
            var field = submission("otters", purpose)
            field.site = site
            XCTAssertEqual(field.decision(for: key), .open(search, place, .chosen), "\(purpose) \(key)")
        }
    }

    /// No guess after a site. Only ⌘T's ⌘Return knows it for a search: the
    /// others keep it as an address typed, as today.
    func testAnAddressAfterASiteIsSearchedForThere() {
        let search = Self.address("http://127.0.0.1:9/site?q=fresh.example")
        var field = submission("fresh.example")
        field.site = site
        XCTAssertEqual(field.decision(for: .plain), .open(search, .tabInFront, .typed))
        field.purpose = .newTab(group: nil)
        XCTAssertEqual(field.decision(for: .command), .open(search, .newTab(group: nil), .chosen))
    }

    // MARK: - an open tab

    func testAnOpenTabPickedIsGoneTo() {
        for purpose in [AddressSubmission.Purpose.pageAddress, .tabSearch] {
            var field = submission("other", purpose)
            field.rows = [open(tab)]
            field.picked = 0
            field.openTabs = [tab]
            for key in [AddressSubmission.Key.plain, .command, .shiftCommand] {
                XCTAssertEqual(field.decision(for: key), .goTo(tab), "\(purpose) \(key)")
            }
        }
    }

    /// Only Return brings it into the empty half of a pair.
    func testTheEmptyHalfOfAPairTakesTheTabIn() {
        var field = submission("other")
        field.overPage = false
        field.rows = [open(tab)]
        field.picked = 0
        field.openTabs = [tab]
        field.tabsForEmptyHalf = [tab]
        XCTAssertEqual(field.decision(for: .plain), .fillEmptyHalf(with: tab))
        XCTAssertEqual(field.decision(for: .command), .goTo(tab))
        field.tabsForEmptyHalf = [UUID()]
        XCTAssertEqual(field.decision(for: .plain), .goTo(tab))
    }

    /// Closed since the row was offered, the row is a place like another.
    func testATabNoLongerOpenIsAPlace() {
        var field = submission("other", .tabSearch)
        field.rows = [open(tab)]
        field.picked = 0
        XCTAssertEqual(field.decision(for: .plain), .open(visited, .newTab(group: nil), .chosen))
    }

    // MARK: - answers that open no page

    func testACommandOnTopRunsUnlessWalkedPast() {
        var field = submission("history")
        field.rows = [row(.command(.history)), row(.search)]
        XCTAssertEqual(field.decision(for: .plain), .run(.history))
        XCTAssertEqual(field.decision(for: .command), .run(.history))
        field.picked = 1
        XCTAssertEqual(field.decision(for: .plain), .open(visited, .tabInFront, .chosen))
        field.rows.reverse()
        field.picked = nil
        XCTAssertEqual(
            field.decision(for: .plain),
            .open(Self.address("http://127.0.0.1:9/main?q=history"), .tabInFront, .chosen),
            "only on top"
        )
    }

    func testTheEmptyTabsRowIsForReturnAlone() {
        var field = submission("")
        field.rows = [row(.command(.openBlankTab))]
        field.picked = 0
        XCTAssertEqual(field.decision(for: .plain), .run(.openBlankTab))
        XCTAssertEqual(field.decision(for: .command), .nothing)
    }

    func testSearchsOwnPageIsShown() {
        for purpose in [AddressSubmission.Purpose.pageAddress, .newTab(group: nil), .tabSearch] {
            for key in [AddressSubmission.Key.plain, .command] {
                XCTAssertEqual(
                    submission("search://settings/privacy", purpose).decision(for: key),
                    .show(InternalPage(.settings, "privacy")),
                    "\(purpose) \(key)"
                )
            }
        }
    }

    /// Only as typed: with a row picked, or a site in the field, it is words.
    func testAnotherAppsLinkIsHandedOver() {
        let link = Self.address("vnc://127.0.0.1")
        var field = submission("vnc://127.0.0.1")
        XCTAssertNotEqual(field.decision(for: .plain), .handOver(link), "no app takes it")
        field.otherApp = { URL(string: $0) }
        XCTAssertEqual(field.decision(for: .plain), .handOver(link))

        var picked = field
        picked.rows = [Suggestion(key: "visited", title: "", url: visited, kind: .visited)]
        picked.picked = 0
        XCTAssertEqual(picked.decision(for: .plain), .open(visited, .tabInFront, .chosen))
        field.site = site
        XCTAssertEqual(
            field.decision(for: .plain),
            .open(Self.address("http://127.0.0.1:9/site?q=vnc%3A%2F%2F127.0.0.1"), .tabInFront, .chosen)
        )
    }

    func testNothingTypedIsRefused() {
        XCTAssertEqual(submission("").decision(for: .plain), .refuse)
        XCTAssertEqual(submission("").decision(for: .command), .refuse)
        XCTAssertEqual(submission(" ", .newTab(group: nil)).decision(for: .command), .refuse)
        var field = submission("", .newTab(group: nil))
        field.site = site
        XCTAssertEqual(field.decision(for: .plain), .refuse)
        XCTAssertEqual(field.decision(for: .command), .refuse)
    }

    func testTabSearchWithNothingToPickIsPutAway() {
        XCTAssertEqual(submission(" ", .tabSearch).decision(for: .plain), .putAway)
        XCTAssertEqual(submission("", .tabSearch).decision(for: .command), .putAway)
    }

    // MARK: - the values

    /// The field over a page, in a window with no tab open but that one.
    private func submission(_ typed: String, _ purpose: AddressSubmission.Purpose = .pageAddress) -> AddressSubmission {
        AddressSubmission(
            typed: typed,
            purpose: purpose,
            overPage: true,
            destination: { words, site in
                if let site {
                    return site.url(for: words)
                }
                return Address.url(from: words) ?? Engine.url(for: words, template: "http://127.0.0.1:9/main?q=%s")
            },
            otherApp: { _ in nil }
        )
    }

    private func row(_ kind: Suggestion.Kind) -> Suggestion {
        Suggestion(key: "row", title: "", url: visited, kind: kind)
    }

    private func open(_ tab: UUID) -> Suggestion {
        Suggestion(key: "Other", title: "", url: visited, kind: .open, tab: tab)
    }

    private static func address(_ text: String) -> URL {
        guard let url = URL(string: text) else {
            preconditionFailure("not an address: \(text)")
        }
        return url
    }
}

import AppKit
import SwiftUI
import XCTest
@testable import Search

/// What is on screen follows the address field's state, wherever the field is
/// drawn. One thing is changed at a time and the field isn't asked to take the
/// keys, so no other change draws the window again in its place.
@MainActor
final class AddressRefreshTests: AddressFieldCase {
    // MARK: - the field

    /// The field comes up over the page, says which key it is up for, and goes.
    func testTheFloatingFieldFollowsItsMode() async throws {
        for (place, split, centred) in [("pane", true, false), ("window", true, true), ("page", false, false)] {
            let field = try await window()
            (field.browser.prefs.splitView, field.browser.prefs.fieldOnWindow) = (split, centred)
            try await field.wait("\(place): no field at rest") { field.prompts.isEmpty }
            for (mode, prompt) in Self.modes {
                field.browser.openField(mode, typed: "")
                try await field.wait("\(place): \(prompt)") { field.prompts == [prompt] }
            }
            field.browser.closeField()
            try await field.wait("\(place): the field goes") { field.prompts.isEmpty }
            field.close()
        }
    }

    /// Over a peek the window draws the field, in every mode.
    func testTheFieldOverAPeekFollowsItsMode() async throws {
        let field = try await window()
        field.browser.peek(AddressFieldWindow.page("peek"), from: field.home)
        field.browser.openField(.pageAddress(AddressMode.PageAddress(editsPeek: true)), typed: "")
        XCTAssertTrue(field.browser.fieldOverPeek)
        try await field.wait("the peek's field") { field.prompts == ["This tab: enter a web address"] }
        field.browser.closeField()
        try await field.wait("the field goes") { field.prompts.isEmpty }
    }

    /// The address bar turns into the field and back, across the top and in
    /// the column.
    func testTheAddressBarFollowsItsMode() async throws {
        let prefs = Shared.prefs
        let saved = prefs.sidebar
        defer { prefs.sidebar = saved }
        for column in [true, false] {
            (prefs.sidebar, prefs.addressLine) = (column, true)
            let field = try await window()
            field.browser.folded = false
            XCTAssertTrue(field.browser.addressLineInSight)
            field.browser.openField(.pageAddress(AddressMode.PageAddress(inAddressLine: true)), typed: "otters")
            try await field.wait("column \(column): the bar is the field") {
                field.shown.map(\.stringValue) == ["otters"] && field.shown.first?.font?.pointSize == 12
            }
            field.browser.openField(.pageAddress(), typed: "otters")
            try await field.wait("column \(column): it floats") {
                field.shown.count == 1 && field.shown.first?.font?.pointSize != 12
            }
            field.browser.closeField()
            try await field.wait("column \(column): the field goes") { field.prompts.isEmpty }
            field.close()
        }
    }

    /// An empty tab's own field takes ⌘K's name and gives it back.
    func testAnEmptyTabsFieldFollowsItsMode() async throws {
        let field = try await window()
        field.browser.newTab()
        try await field.wait("its own field") { field.prompts == ["Enter a web address"] }
        field.browser.openField(.tabSearch(), typed: "")
        try await field.wait("⌘K's") { field.prompts == ["Switch to an open tab"] }
        field.browser.closeField()
        try await field.wait("its own again") { field.prompts == ["Enter a web address"] }
    }

    /// The field coming up takes the keys, and the page has them back when it goes.
    func testTheKeysFollowTheField() async throws {
        let field = try await window()
        let tab = field.browser.newTab()
        try tab.go(to: XCTUnwrap(URL(string: "about:blank")))
        let page = tab.web
        try await field.wait("the page has the keys") { field.window.firstResponder === page }
        field.browser.openField(.pageAddress(), typed: "")
        try await field.waitForFieldToSettle()
        field.browser.closeField()
        try await field.wait("the page has them back") { field.window.firstResponder === page }
    }

    /// The field asks for words for the site put in it, until it is taken out.
    func testTheFieldFollowsItsSite() async throws {
        let field = try await window()
        field.browser.openField(.pageAddress(), typed: "")
        try await field.wait("⌘L's field") { field.prompts == ["This tab: enter a web address"] }
        field.browser.siteChip = AddressFieldWindow.site
        try await field.wait("the site") { field.prompts == ["Search Site"] }
        field.browser.siteChip = nil
        try await field.wait("no site") { field.prompts == ["This tab: enter a web address"] }
    }

    /// The field shows the words put in it, their ending, and the row walked to.
    func testTheFieldFollowsItsWordsAndRow() async throws {
        let field = try await window()
        let browser = field.browser
        let other = field.addPage("other")
        browser.openField(.tabSearch(), typed: "")
        let key = try XCTUnwrap(browser.offers.first { $0.tab == other.id }?.key)
        try await field.wait("the row picked") { field.shown.map(\.stringValue) == [key] }
        browser.picked = nil
        try await field.wait("no row picked") { field.shown.map(\.stringValue) == [""] }
        browser.openField(.pageAddress(), typed: "otters.exa")
        try await field.wait("the words") { field.shown.map(\.stringValue) == ["otters.exa"] }
        browser.addressSession.updateRows { $0.ending = "mple" }
        try await field.wait("their ending") { field.shown.map(\.stringValue) == ["otters.example"] }
        // A row picked by what was typed isn't shown in the field until it is
        // walked to, which picks the same row.
        browser.openField(.tabSearch(), typed: "")
        browser.addressSession.updateRows { $0.pick($0.picked, byTyping: true) }
        try await field.wait("the row typing picked") { field.shown.map(\.stringValue) == [""] }
        browser.picked = 0
        try await field.wait("the same row walked to") { field.shown.map(\.stringValue) == [key] }
    }

    // MARK: - what stands around it

    /// The list is as tall as what it offers: rows, a site, or ⌘K's note.
    func testTheListFollowsWhatIsOffered() async throws {
        let field = try await window(drawn: false)
        let browser = field.browser
        let list = NSHostingView(rootView: Omnibox(browser: browser, over: false, listOnly: 400))
        XCTAssertEqual(list.fittingSize.height, 0)
        browser.openField(.tabSearch(), typed: "")
        XCTAssertNotNil(browser.switcherNote)
        try await field.wait("⌘K's note") { list.fittingSize.height > 0 }
        browser.openField(.pageAddress(), typed: "")
        try await field.wait("no list") { list.fittingSize.height == 0 }
        browser.typed = "otters"
        try await field.wait("a row") { list.fittingSize.height > 0 }
        let first = list.fittingSize.height
        let later = try Suggestion(
            key: "otters.example",
            title: "",
            url: XCTUnwrap(URL(string: "https://otters.example")),
            kind: .suggested
        )
        browser.addressSession.updateRows { $0.offers.append(later) }
        try await field.wait("a row that came later") { list.fittingSize.height > first }
        let rows = list.fittingSize.height
        browser.addressSession.updateRows { $0.siteOffer = AddressFieldWindow.site }
        try await field.wait("the site above them") { list.fittingSize.height > rows }
        browser.addressSession.updateRows { $0.siteOffer = nil }
        try await field.wait("the rows alone") { list.fittingSize.height == rows }
        browser.closeField()
        try await field.wait("gone with the field") { list.fittingSize.height == 0 }
    }

    /// ⌘T's tiles stand under it until something is typed, and under no other
    /// key's field.
    func testTheTilesUnderTheFieldFollowIt() async throws {
        let field = try await window(drawn: false)
        let browser = field.browser
        browser.prefs.homeTiles = true
        let tiles = NSHostingView(rootView: HomeTiles(browser: browser, floating: true))
        XCTAssertEqual(tiles.fittingSize.height, 0)
        browser.openField(.newTab(), typed: "")
        try await field.wait("⌘T's tiles") { tiles.fittingSize.height > 0 }
        browser.typed = "o"
        try await field.wait("none once typed") { tiles.fittingSize.height == 0 }
        browser.typed = ""
        try await field.wait("back with no words") { tiles.fittingSize.height > 0 }
        browser.openField(.pageAddress(), typed: "")
        try await field.wait("none for ⌘L") { tiles.fittingSize.height == 0 }
    }

    /// On an empty tab, the tiles, the iPhone line and the tabs a split's empty
    /// half offers go once something is typed.
    func testWhatAnEmptyTabShowsFollowsItsWords() async throws {
        let field = try await window(drawn: false)
        let browser = field.browser
        browser.prefs.homeTiles = true
        let recent = browser.prefs.recentInNewTab
        browser.prefs.recentInNewTab = false
        defer { browser.prefs.recentInNewTab = recent }
        let blank = browser.newTab()
        XCTAssertTrue(IPhoneAsk.newTabShows(in: browser))
        let views: [(name: String, view: NSView)] = [
            ("tiles", NSHostingView(rootView: HomeGrid(browser: browser))),
            ("iPhone line", NSHostingView(rootView: IPhoneAskNewTab(browser: browser))),
            ("open tabs", NSHostingView(rootView: OpenTabsUntilTyped(browser: browser, blank: blank))),
        ]
        for (name, view) in views {
            browser.typed = ""
            try await field.wait("\(name) shown") { view.fittingSize.height > 0 }
            browser.typed = "o"
            try await field.wait("\(name) gone") { view.fittingSize.height == 0 }
        }
    }

    /// They go with the empty tab and come back with it, with nothing typed in
    /// either. The view stays where it is in a window without splits.
    func testWhatAnEmptyTabShowsFollowsTheTabInFront() async throws {
        let field = try await window(drawn: false)
        let browser = field.browser
        let recent = browser.prefs.recentInNewTab
        browser.prefs.recentInNewTab = false
        defer { browser.prefs.recentInNewTab = recent }
        let blank = browser.newTab()
        let views: [(name: String, view: NSView)] = [
            ("tiles", NSHostingView(rootView: HomeGrid(browser: browser))),
            ("iPhone line", NSHostingView(rootView: IPhoneAskNewTab(browser: browser))),
        ]
        browser.prefs.homeTiles = true
        for (name, view) in views {
            try await field.wait("\(name) shown") { view.fittingSize.height > 0 }
            browser.select(field.home)
            try await field.wait("\(name) gone") { view.fittingSize.height == 0 }
            browser.select(blank)
            try await field.wait("\(name) back") { view.fittingSize.height > 0 }
        }
    }

    // MARK: - what stays still

    /// Words, their rows, a walk down them and letting go of ⌘ are the field's
    /// alone: the window, the column, the tabs and the menus aren't drawn again.
    ///
    /// The waits give SwiftUI turns of the run loop to draw in: nothing says that
    /// it had nothing to draw.
    func testTypingDrawsTheFieldAlone() async throws {
        let prefs = Shared.prefs
        let saved = prefs.sidebar
        defer { prefs.sidebar = saved }
        let front = Front.shared.browser
        defer { Front.shared.set(front) }
        for column in [true, false] {
            prefs.sidebar = column
            let field = try await window()
            let browser = field.browser
            field.addPage("other")
            field.addPage("third")
            Front.shared.set(browser)
            for (mode, prompt) in Self.modes {
                browser.openField(mode, typed: "")
                try await field.wait(prompt) { field.prompts == [prompt] }
                try await Task.sleep(for: .milliseconds(400))
                Bench.bodies = [:]
                var menus = 0
                let watch = Front.shared.objectWillChange.sink { menus += 1 }
                defer { watch.cancel() }
                for words in ["o", "ot", "oth", ""] {
                    browser.typed = words
                    try await Task.sleep(for: .milliseconds(20))
                }
                browser.landSummon()
                if browser.summoning {
                    browser.stepSummon()
                } else {
                    browser.walk(1)
                }
                try await Task.sleep(for: .milliseconds(20))
                browser.walk(-1)
                XCTAssertEqual(Bench.bodies, [:], "column \(column), \(prompt)")
                XCTAssertEqual(menus, 0, "column \(column), \(prompt)")
            }
            field.close()
        }
    }

    private static let modes: [(AddressMode, String)] = [
        (.newTab(), "New tab: enter a web address"),
        (.pageAddress(), "This tab: enter a web address"),
        (.tabSearch(), "Switch to an open tab"),
    ]
}

private extension AddressFieldWindow {
    /// The address fields in the window, one on its way out left out.
    var shown: [AddressField.Field] {
        func fields(in view: NSView) -> [AddressField.Field] {
            (view as? AddressField.Field).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        return window.contentView.map(fields) ?? []
    }

    /// What each asks for while it is empty.
    var prompts: [String] {
        shown.compactMap { $0.placeholderAttributedString?.string }
    }
}

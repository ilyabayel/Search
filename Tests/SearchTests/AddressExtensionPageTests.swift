import AppKit
import WebKit
import XCTest
@testable import Search

/// The address field over an extension's new tab page: up and empty over it,
/// away for a page that focuses a box of its own, and never closed under
/// words already typed. The extension is a folder made here, really loaded.
@available(macOS 15.4, *)
@MainActor
final class AddressExtensionPageTests: AddressFieldCase {
    private var made: AddressFieldWindow?
    private var folder: URL?
    private var id = ""

    private var field: AddressFieldWindow {
        guard let made else {
            preconditionFailure("no extension installed yet")
        }
        return made
    }

    override func tearDown() async throws {
        try uninstall()
        try await super.tearDown()
    }

    private func uninstall() throws {
        made = nil
        if !id.isEmpty {
            Extensions.shared.defaults.removeObject(forKey: Browser.ownBoxKey(id))
            Extensions.shared.defaults.removeObject(forKey: "extensions.newtab.\(id)")
            Extensions.shared.remove(id)
            id = ""
        }
        if let folder {
            try FileManager.default.removeItem(at: folder)
        }
        folder = nil
    }

    /// Whether the page focused a box of its own the last time.
    private var remembered: Bool {
        get { Extensions.shared.defaults.bool(forKey: Browser.ownBoxKey(id)) }
        set { Extensions.shared.defaults.set(newValue, forKey: Browser.ownBoxKey(id)) }
    }

    private func install(_ body: String) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("address-newtab-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        let manifest: [String: Any] = [
            "manifest_version": 3,
            "name": "New tab page",
            "version": "1.0",
            "chrome_url_overrides": ["newtab": "newtab.html"],
        ]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appendingPathComponent("manifest.json"))
        try "<!doctype html><title>New tab page</title>\(body)"
            .write(to: folder.appendingPathComponent("newtab.html"), atomically: true, encoding: .utf8)
        // A page of an extension runs no script written into it.
        try "addEventListener('load', () => setTimeout(() => box.focus(), 300));"
            .write(to: folder.appendingPathComponent("late.js"), atomically: true, encoding: .utf8)
        id = Crx.unpackedID(for: URL(fileURLWithPath: Crx.realPath(of: folder), isDirectory: true))
        made = try await window()
        Extensions.shared.installFolder(at: folder, confirm: false)
        try await field.wait("the extension loaded") { Extensions.shared.contexts[self.id]?.isLoaded == true }
        Extensions.shared.setNewTabPage(id)
        XCTAssertNotNil(Extensions.shared.newTabPage)
    }

    private func assertOnThePage(_ tab: Search.Tab?, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(tab?.address?.host, id, file: file, line: line)
    }

    /// The field at once, empty, over the page, with the keys. It stays over a
    /// page that focuses nothing, and Escape leaves the page.
    func testTheFieldComesUpOverThePage() async throws {
        try await install("<input id=box>")
        field.browser.launch()
        XCTAssertTrue(field.browser.editing, "before the page has loaded")
        XCTAssertFalse(field.browser.launching, "the page is a tab already")
        XCTAssertEqual(field.browser.typed, "")
        assertOnThePage(field.browser.active)
        XCTAssertEqual(field.browser.tabs.count, 2)
        try await field.waitForField()
        // Past the last look at the page, 0.8 s after it loads.
        try await field.wait("the page loaded") { self.field.browser.active?.loading == false }
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertTrue(field.browser.editing)
        XCTAssertFalse(remembered)

        XCTAssertTrue(try field.escape())
        field.assertClosed()
        assertOnThePage(field.browser.active)
    }

    /// A page with its own box in focus gets the keys, and next time the field
    /// never comes up.
    func testAPageThatFocusesItsOwnBoxPutsTheFieldAway() async throws {
        try await install("<input id=box autofocus>")
        field.browser.launch()
        XCTAssertTrue(field.browser.editing)
        try await field.wait("the field went") { !self.field.browser.editing }
        XCTAssertTrue(remembered)
        assertOnThePage(field.browser.active)

        field.browser.select(field.home)
        field.browser.launch()
        XCTAssertFalse(field.browser.editing, "not even for a moment")
        assertOnThePage(field.browser.active)
        try await Task.sleep(for: .milliseconds(1500))
        XCTAssertFalse(field.browser.editing)
    }

    /// A moment after it has loaded, by its script, is soon enough.
    func testAPageThatFocusesItsBoxLatePutsTheFieldAway() async throws {
        try await install("<input id=box><script src=late.js></script>")
        field.browser.launch()
        try await field.wait("the field went") { !self.field.browser.editing }
        XCTAssertTrue(remembered)
    }

    /// Remembered as focusing a box, but it no longer does: the field comes up
    /// late, and at once the time after.
    func testAPageThatStoppedFocusingItsBoxGetsTheField() async throws {
        try await install("<input id=box>")
        remembered = true
        field.browser.launch()
        XCTAssertFalse(field.browser.editing)
        try await field.wait("the field came up") { self.field.browser.editing }
        XCTAssertEqual(field.browser.typed, "")
        XCTAssertFalse(remembered)
        try await field.waitForField()
    }

    /// Words typed before the page focuses its box keep the field.
    func testWordsTypedFirstKeepTheField() async throws {
        try await install("<input id=box autofocus>")
        field.browser.launch()
        field.browser.typed = "otters"
        try await field.wait("the page loaded") { self.field.browser.active?.loading == false }
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertTrue(field.browser.editing)
        XCTAssertEqual(field.browser.typed, "otters")
        XCTAssertFalse(remembered)
    }

    /// Gone to another tab first: its field is not the page's to raise or close.
    func testLeavingThePageLeavesTheNextTabsFieldAlone() async throws {
        for focuses in [true, false] {
            try await install(focuses ? "<input id=box autofocus>" : "<input id=box>")
            remembered = !focuses
            field.browser.launch()
            field.browser.select(field.home)
            if focuses {
                field.browser.edit()
            }
            try await Task.sleep(for: .milliseconds(1800))
            XCTAssertEqual(field.browser.editing, focuses)
            XCTAssertEqual(field.browser.activeID, field.home.id)
            try uninstall()
        }
    }

    /// New Tab in Group brings the page and its field too, in the group.
    func testNewTabInAGroupComesUpTheSameWay() async throws {
        try await install("<input id=box>")
        let group = field.browser.addTabGroup(containing: field.home)
        for own in [false, true] {
            remembered = own
            field.browser.select(field.home)
            field.browser.newTab(inGroup: group)
            assertOnThePage(field.browser.active)
            XCTAssertEqual(field.browser.active?.groupID, group)
            XCTAssertEqual(field.browser.editing, !own)
            XCTAssertEqual(field.browser.typed, "")
        }
    }

    /// ⌘T over ⌘K: the page's field is empty, with none of ⌘K's rows.
    func testTabSearchIsLeftForThePage() async throws {
        try await install("<input id=box>")
        field.browser.summon()
        field.browser.typed = "home"
        field.browser.launch()
        assertOnThePage(field.browser.active)
        XCTAssertFalse(field.browser.summoning)
        XCTAssertTrue(field.browser.editing)
        XCTAssertEqual(field.browser.typed, "")
        XCTAssertEqual(field.browser.offers, [], "not the open tabs")
        XCTAssertNil(field.browser.picked)
    }
}

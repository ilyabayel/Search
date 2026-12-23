import XCTest
@testable import Search

/// What the address field is up for, as a value: no window, no tab.
final class AddressModeTests: XCTestCase {
    func testEachModeHasOnlyItsOwnFacts() {
        let group = UUID()
        let inBar = AddressMode.PageAddress(inAddressLine: true, editsPeek: false)
        let held = AddressMode.TabSearch(commandHeld: true)
        for (mode, open, new, into, page, search) in [
            (AddressMode.closed, false, false, UUID?.none, AddressMode.PageAddress?.none, AddressMode.TabSearch?.none),
            (.pageAddress(inBar), true, false, nil, inBar, nil),
            (.newTab(), true, true, nil, nil, nil),
            (.newTab(group: group), true, true, group, nil, nil),
            (.tabSearch(held), true, false, nil, nil, held),
        ] {
            XCTAssertEqual(mode.isOpen, open, "\(mode)")
            XCTAssertEqual(mode.isNewTab, new, "\(mode)")
            XCTAssertEqual(mode.newTabGroup, into, "\(mode)")
            XCTAssertEqual(mode.pageAddress, page, "\(mode)")
            XCTAssertEqual(mode.tabSearch, search, "\(mode)")
        }
    }

    /// ⌘ held and the list walked are two facts: only a walk ends in a pick.
    func testLettingGoOfCommandTellsAWalkFromAPress() {
        var mode = AddressMode.tabSearch(AddressMode.TabSearch(commandHeld: true))
        XCTAssertFalse(mode.letGoOfCommand())
        XCTAssertEqual(mode, .tabSearch(), "still up, and the next ⌘K is a fresh press")

        mode = .tabSearch(AddressMode.TabSearch(commandHeld: true))
        mode.walk()
        XCTAssertEqual(mode, .tabSearch(AddressMode.TabSearch(commandHeld: true, walked: true)))
        XCTAssertTrue(mode.letGoOfCommand())
        XCTAssertEqual(mode, .tabSearch())
    }

    func testOnlyTabSearchIsWalked() {
        for start in [AddressMode.closed, .pageAddress(), .newTab(group: UUID())] {
            var mode = start
            mode.walk()
            XCTAssertFalse(mode.letGoOfCommand(), "\(start)")
            XCTAssertEqual(mode, start)
        }
    }

    func testOnlyAWalkGoesUndrawn() {
        let walked = AddressMode.tabSearch(AddressMode.TabSearch(walked: true))
        XCTAssertTrue(walked.onlyWalks(from: .tabSearch()))
        XCTAssertTrue(walked.onlyWalks(from: walked), "a second step")
        XCTAssertFalse(walked.onlyWalks(from: .closed))
        XCTAssertFalse(AddressMode.newTab(group: UUID()).onlyWalks(from: .newTab()))
    }
}

import AppKit
import XCTest
@testable import Search

/// A test run beeps at nobody (Platform/AppKit/Feedback.swift).
@MainActor
final class FeedbackTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        TestWorld.enter()
    }

    func testATestRunIsQuiet() {
        XCTAssertTrue(Feedback.quiet)
    }

    /// AppKit's own answer to a key nothing took is replaced, for windows too.
    func testAKeyNothingTakesStopsShortOfTheSystemSound() throws {
        let selector = #selector(NSResponder.noResponder(for:))
        let ours = try XCTUnwrap(class_getInstanceMethod(NSResponder.self, selector))
        let windows = try XCTUnwrap(class_getInstanceMethod(NSWindow.self, selector))
        XCTAssertNotNil(imp_getBlock(method_getImplementation(ours)))
        XCTAssertEqual(method_getImplementation(windows), method_getImplementation(ours))
    }
}

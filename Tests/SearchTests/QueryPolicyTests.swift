import Foundation
import XCTest
@testable import Search

final class QueryPolicyTests: XCTestCase {
    func testOnlyEnabledSuggestionsAskTheEngine() {
        XCTAssertNil(question(enabled: false))
        XCTAssertEqual(question()?.absoluteString, "https://suggest.example/?q=caf%C3%A9%20cr%C3%A8me")
    }

    func testPrivateTabsAndTabSwitcherStayLocal() {
        XCTAssertNil(question(isPrivate: true))
        XCTAssertNil(question(isTabSwitcher: true))
        XCTAssertNil(question(isPrivate: true, siteHost: "search.example"))
    }

    func testShortcutAndSiteEligibility() {
        XCTAssertNil(question(matchesShortcut: true))
        XCTAssertNil(question(siteHost: "other.example"))
        XCTAssertNil(question(siteHost: "search.example", engineHost: nil))
        XCTAssertNil(question(enabled: false, siteHost: "search.example"))
        XCTAssertNotNil(question(siteHost: "search.example"))
        XCTAssertNotNil(question(matchesShortcut: true, siteHost: "search.example"))
    }

    func testOnlyOrdinarySearchWordsAreEligible() {
        for text in ["coffee shop", "what is node.js", "東京 天気", "re: meeting notes", "10:30 train"] {
            XCTAssertNotNil(question(typed: text), text)
        }
        for text in [
            "",
            " ",
            "\n",
            "line one\nline two",
            "https://example.com",
            "example.com",
            "127.0.0.1",
            "about:blank",
            "mailto:me@example.com",
            "javascript:alert(1)",
            "/tmp/file",
            "~/Desktop",
            "./build.sh",
            "../secret",
            "C:\\Users\\x",
            "src/main.swift",
            "me@example.com",
            "write to me@example.org",
            "fakePassword123",
            "fakeToken000000000111111111",
            "4111-1111-1111-1111",
            String(repeating: "x", count: 24),
        ] {
            XCTAssertNil(question(typed: text), text)
            XCTAssertNil(question(typed: text, siteHost: "search.example"), text)
        }
        // Address recognition supplies this fact even when the text itself
        // has no punctuation or scheme.
        XCTAssertNil(question(typed: "localhost", isAddress: true))
        XCTAssertNil(question(typed: "[::1]:3000", isAddress: true))
    }

    func testTextLengthBoundary() {
        let limit = String(repeating: "a ", count: 39) + "ab"
        XCTAssertNotNil(question(typed: limit))
        XCTAssertNil(question(typed: limit + "c"))
    }

    func testIneligibleTextDoesNotNeedAddressOrEngineFacts() {
        for policy in [
            QueryPolicy(typed: "coffee", enabled: false, isPrivate: false, isTabSwitcher: false, siteHost: nil),
            QueryPolicy(typed: "coffee", enabled: true, isPrivate: true, isTabSwitcher: false, siteHost: nil),
            QueryPolicy(typed: "coffee", enabled: true, isPrivate: false, isTabSwitcher: true, siteHost: nil),
            QueryPolicy(typed: " ", enabled: true, isPrivate: false, isTabSwitcher: false, siteHost: nil),
        ] {
            XCTAssertNil(policy.question(
                isAddress: unexpectedFact(false),
                matchesShortcut: unexpectedFact(false),
                engineHost: unexpectedFact(nil),
                endpoint: unexpectedFact(nil)
            ))
        }
    }

    private func unexpectedFact<T>(_ value: T) -> T {
        XCTFail("Ineligible input should not require this fact")
        return value
    }

    func testARequestNeedsAnAllowedEndpoint() {
        XCTAssertNil(question(endpoint: nil))
        let loopback = "http://localhost:9/?q=%s"
        XCTAssertNil(question(endpoint: .init(template: loopback, allowsLoopbackHTTP: false)))
        XCTAssertEqual(
            question(endpoint: .init(template: loopback, allowsLoopbackHTTP: true))?.host(),
            "localhost"
        )
        for template in ["http://example.com/?q=%s", "ftp://127.0.0.1/?q=%s", "file:///tmp/%s"] {
            XCTAssertNil(question(endpoint: .init(template: template, allowsLoopbackHTTP: true)), template)
        }
    }

    private func question(
        typed: String = "  café crème  ",
        enabled: Bool = true,
        isPrivate: Bool = false,
        isTabSwitcher: Bool = false,
        matchesShortcut: Bool = false,
        isAddress: Bool = false,
        siteHost: String? = nil,
        engineHost: String? = "search.example",
        endpoint: QueryPolicy.Endpoint? = .init(
            template: "https://suggest.example/?q=%s",
            allowsLoopbackHTTP: false
        )
    ) -> URL? {
        QueryPolicy(
            typed: typed,
            enabled: enabled,
            isPrivate: isPrivate,
            isTabSwitcher: isTabSwitcher,
            siteHost: siteHost
        ).question(
            isAddress: isAddress,
            matchesShortcut: matchesShortcut,
            engineHost: engineHost,
            endpoint: endpoint
        )
    }
}

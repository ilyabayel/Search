import Foundation
import SearchSuggestions
import Testing

struct QueryPolicyTests {
    @Test func onlyEnabledSuggestionsAskTheEngine() {
        #expect(question(enabled: false) == nil)
        #expect(question()?.absoluteString == "https://suggest.example/?q=caf%C3%A9%20cr%C3%A8me")
    }

    @Test func privateTabsAndTabSwitcherStayLocal() {
        #expect(question(isPrivate: true) == nil)
        #expect(question(isTabSwitcher: true) == nil)
        #expect(question(isPrivate: true, siteHost: "search.example") == nil)
    }

    @Test func shortcutAndSiteEligibility() {
        #expect(question(matchesShortcut: true) == nil)
        #expect(question(siteHost: "other.example") == nil)
        #expect(question(siteHost: "search.example", engineHost: nil) == nil)
        #expect(question(enabled: false, siteHost: "search.example") == nil)
        #expect(question(siteHost: "search.example") != nil)
        #expect(question(matchesShortcut: true, siteHost: "search.example") != nil)
    }

    @Test func onlyOrdinarySearchWordsAreEligible() {
        for text in ["coffee shop", "what is node.js", "東京 天気", "re: meeting notes", "10:30 train"] {
            #expect(question(typed: text) != nil, "\(text)")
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
            #expect(question(typed: text) == nil, "\(text)")
            #expect(question(typed: text, siteHost: "search.example") == nil, "\(text)")
        }
        // Address recognition supplies this fact even when the text itself
        // has no punctuation or scheme.
        #expect(question(typed: "localhost", isAddress: true) == nil)
        #expect(question(typed: "[::1]:3000", isAddress: true) == nil)
    }

    @Test func textLengthBoundary() {
        let limit = String(repeating: "a ", count: 39) + "ab"
        #expect(question(typed: limit) != nil)
        #expect(question(typed: limit + "c") == nil)
    }

    @Test func ineligibleTextDoesNotNeedAddressOrEngineFacts() {
        for policy in [
            QueryPolicy(typed: "coffee", enabled: false, isPrivate: false, isTabSwitcher: false, siteHost: nil),
            QueryPolicy(typed: "coffee", enabled: true, isPrivate: true, isTabSwitcher: false, siteHost: nil),
            QueryPolicy(typed: "coffee", enabled: true, isPrivate: false, isTabSwitcher: true, siteHost: nil),
            QueryPolicy(typed: " ", enabled: true, isPrivate: false, isTabSwitcher: false, siteHost: nil),
        ] {
            #expect(policy.question(
                isAddress: unexpectedFact(false),
                matchesShortcut: unexpectedFact(false),
                engineHost: unexpectedFact(nil),
                endpoint: unexpectedFact(nil),
                expand: { _, _ in unexpectedFact(nil) }
            ) == nil)
        }
    }

    private func unexpectedFact<T>(_ value: T) -> T {
        Issue.record("Ineligible input should not require this fact")
        return value
    }

    @Test func aRequestNeedsAnAllowedEndpoint() {
        #expect(question(endpoint: nil) == nil)
        let loopback = "http://localhost:9/?q=%s"
        #expect(question(endpoint: .init(template: loopback, allowsLoopbackHTTP: false)) == nil)
        #expect(question(endpoint: .init(template: loopback, allowsLoopbackHTTP: true))?.host() == "localhost")
        for template in ["http://example.com/?q=%s", "ftp://127.0.0.1/?q=%s", "file:///tmp/%s"] {
            #expect(question(endpoint: .init(template: template, allowsLoopbackHTTP: true)) == nil, "\(template)")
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
            endpoint: endpoint,
            expand: expand
        )
    }
}

/// Search supplies its own template expansion. These tests need only enough of
/// one to observe the destination: trimmed words, percent-encoded.
private func expand(_ words: String, _ template: String) -> URL? {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._~")
    return words.trimmingCharacters(in: .whitespacesAndNewlines)
        .addingPercentEncoding(withAllowedCharacters: allowed)
        .flatMap { URL(string: template.replacingOccurrences(of: "%s", with: $0)) }
}

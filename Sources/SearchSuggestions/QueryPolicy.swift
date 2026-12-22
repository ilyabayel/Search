import Foundation

/// The field's decision to ask an engine, shared by dispatch and reply validation.
package struct QueryPolicy {
    /// Search's rule for putting words into a template, giving the URL to ask.
    package typealias Expand = (_ words: String, _ template: String) -> URL?

    /// Longer than this, it is a paragraph or a paste, not a search.
    private static let longest = 80

    let typed: String
    let enabled: Bool
    let isPrivate: Bool
    let isTabSwitcher: Bool
    let siteHost: String?

    package init(typed: String, enabled: Bool, isPrivate: Bool, isTabSwitcher: Bool, siteHost: String?) {
        self.typed = typed
        self.enabled = enabled
        self.isPrivate = isPrivate
        self.isTabSwitcher = isTabSwitcher
        self.siteHost = siteHost
    }

    /// Derive the remaining facts only when needed, preserving short-circuiting
    /// on every keystroke. These expressions are evaluated synchronously.
    package func question(
        isAddress: @autoclosure () -> Bool,
        matchesShortcut: @autoclosure () -> Bool,
        engineHost: @autoclosure () -> String?,
        endpoint: @autoclosure () -> Endpoint?,
        expand: Expand
    ) -> URL? {
        guard enabled, !isTabSwitcher, !isPrivate, Self.sendable(typed, isAddress: isAddress()) else {
            return nil
        }
        if let siteHost {
            // A chip takes precedence over shortcuts, but only the chosen
            // engine's own site may ask it for suggestions.
            guard siteHost == engineHost() else {
                return nil
            }
        } else if matchesShortcut() {
            return nil
        }
        return endpoint()?.url(for: typed, expand: expand)
    }

    /// The configured suggestions destination, with permission for HTTP
    /// loopback supplied explicitly by the test adapter.
    package struct Endpoint: Equatable {
        let template: String
        let allowsLoopbackHTTP: Bool

        package init(template: String, allowsLoopbackHTTP: Bool) {
            self.template = template
            self.allowsLoopbackHTTP = allowsLoopbackHTTP
        }

        package func url(for words: String, expand: Expand) -> URL? {
            guard let url = expand(words, template),
                  let scheme = url.scheme?.lowercased()
            else {
                return nil
            }
            if scheme == "https" {
                return url
            }
            if allowsLoopbackHTTP, scheme == "http", Self.isTestHost(url.host() ?? "") {
                return url
            }
            return nil
        }

        package static func isTestHost(_ host: String) -> Bool {
            ["127.0.0.1", "localhost"].contains(host)
        }
    }

    /// Whether these words may leave the Mac at all. Only plain words do:
    /// nothing with a scheme, nothing shaped like a host, a path or an
    /// email, nothing long, and nothing that reads like a password or a key.
    package static func sendable(_ typed: String, isAddress: @autoclosure () -> Bool) -> Bool {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= longest else {
            return false
        }
        guard !text.contains(where: \.isNewline) else {
            return false
        }
        // An address the field would go to: a scheme, a host, localhost, an IP.
        if isAddress() {
            return false
        }
        let tokens = text.split(whereSeparator: \.isWhitespace)
        let first = tokens.first.map(String.init) ?? text
        // A scheme, of any kind: mailto:x, javascript:…, localhost:3000.
        if first.first?.isLetter == true,
           let colon = first.firstIndex(of: ":"),
           first.index(after: colon) < first.endIndex,
           first[..<colon].allSatisfy({ $0.isLetter || $0.isNumber || "+.-".contains($0) }) {
            return false
        }
        // A path on this Mac, or one of a project's files.
        if first.hasPrefix("/") || first.hasPrefix("~") || first.hasPrefix("./") || first.hasPrefix("../")
            || text.contains("\\") {
            return false
        }
        for token in tokens {
            // Host-like (a dot and no space within it) or a path (a slash).
            if tokens.count == 1, token.contains(".") || token.contains("/") {
                return false
            }
            // An email address, anywhere in it.
            if token.contains("@"), token.contains(".") {
                return false
            }
            if secretLike(token) {
                return false
            }
        }
        return true
    }

    /// A long run with no space that mixes letters and digits, or reads as
    /// a key's encoding: a password, a token, a card or account number.
    private static func secretLike<S: StringProtocol>(_ token: S) -> Bool {
        let letters = token.contains(where: \.isLetter)
        let digits = token.contains(where: \.isNumber)
        if token.count >= 12, letters, digits {
            return true
        }
        // A long number: a card, a phone, an account.
        if token.count >= 9, digits, token.allSatisfy({ $0.isNumber || $0 == "-" }) {
            return true
        }
        // Long and unbroken, in the alphabet keys are written in.
        if token.count >= 24, token.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+/=_-".contains($0)) }) {
            return true
        }
        return false
    }
}

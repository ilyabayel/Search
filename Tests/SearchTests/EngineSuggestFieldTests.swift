import AppKit
import SearchSuggestions
import XCTest
@testable import Search

// Exercise the same field commands used by the inline and floating address
// fields, with real HTTP responses from a loopback-only origin.
extension EngineSuggestTests {
    func testFieldDoesNotSendIneligibleText() async throws {
        let server = try LocalPageServer([:])
        try await withSuggestionFields(server) { browser in
            let sent = browser.suggestionDiagnostics.asked
            let paths = server.requests
            @MainActor func withheld(_ words: String) async throws {
                browser.typed = words
                try await Task.sleep(for: .milliseconds(250))
                XCTAssertEqual(browser.suggestionDiagnostics.asked, sent, words)
                XCTAssertEqual(server.requests, paths, words)
                XCTAssertFalse(browser.offers.contains { $0.kind == .suggested }, words)
            }

            browser.prefs.engineSuggests = false
            try await withheld("violet fern")
            browser.prefs.engineSuggests = true
            for words in [
                "",
                "   ",
                "https://private.example/path",
                "~/synthetic/file",
                "src/private.swift",
                "sample@example.invalid",
                "fakeToken123456789",
                "4111111111111111",
                "one\ntwo",
            ] {
                try await withheld(words)
            }
            browser.prefs.keywords = [Keyword(keyword: "zz", template: "https://site.example/?q=%s")]
            try await withheld("zz violet fern")
            browser.typed = ""
            browser.siteChip = SearchSite(name: "Other", host: "site.example", template: "https://site.example/?q=%s")
            try await withheld("violet fern")
            browser.typed = ""
            browser.siteChip = nil
            browser.summon()
            try await withheld("violet fern")
            browser.dismiss()
            browser.newShyTab()
            XCTAssertEqual(browser.active?.shy, true)
            try await withheld("violet fern")
        }
    }

    func testFieldMergesLocalAndEngineRowsAndKeepsThePickedRow() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(
                #"["violet",["violet fern","Violet Fern","violet moss","violet vine","violet leaf","violet seed","violet root","violet stem"]]"#
            ),
            "/violet f": answer(#"["violet f",["violet flower"]]"#, gate: pending),
            "/search/violet fern": .init(type: "text/html", body: "<title>Local result</title>"),
        ])
        try await withSuggestionFields(server) { browser in
            browser.prefs.engine = .custom
            browser.prefs.customEngine = template(server, prefix: "/search/")
            browser.typed = "violet"
            let expected = ["violet fern", "violet moss", "violet vine", "violet leaf", "violet seed", "violet root"]
            try await waitFor { engineRows(browser) == expected }
            XCTAssertEqual(browser.offers.map(\.key), ["violet"] + expected)
            XCTAssertEqual(browser.offers.first?.kind, .search)
            browser.typed = "violet fern"
            XCTAssertTrue(engineRows(browser).isEmpty, "an exact prior suggestion isn't repeated")
            browser.typed = "violet f"
            XCTAssertEqual(engineRows(browser), ["violet fern"], "reuse only matching prefixes while waiting")
            let ranking = SuggestionRanking(localKeys: ["violet f"])
            XCTAssertEqual(engineRows(browser), ranking.retainedWords(for: "violet f", previous: expected))
            XCTAssertNil(browser.picked)
            try await waitFor { server.requests.last == "/violet f" }
            let cancelled = browser.suggestionDiagnostics.cancelled
            let timeouts = browser.suggestionDiagnostics.tooSlow
            browser.walk(1)
            browser.walk(1)
            XCTAssertEqual(browser.picked, 1)
            XCTAssertNil(ranking.replacementWords(from: ["violet flower"], picked: browser.picked))
            XCTAssertEqual(browser.offers.dropFirst().first?.key, "violet fern")
            let displayed = browser.addressSession.offers
            pending.signal()
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(browser.addressSession.offers, displayed, "a selected engine row stays in place")
            XCTAssertEqual(browser.addressSession.picked, 1)
            browser.submit()
            XCTAssertEqual(
                browser.suggestionDiagnostics.cancelled,
                cancelled,
                "the reply finished before submitting"
            )
            XCTAssertEqual(browser.suggestionDiagnostics.tooSlow, timeouts)
            XCTAssertEqual(browser.active?.address, server.url("/search/violet%20fern"))
            XCTAssertTrue(engineRows(browser).isEmpty)
        }
    }

    func testChangingEngineWhileAReplyIsPendingDiscardsTheCachedRows() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(#"["violet",["violet fern"]]"#),
            "/violet f": answer(#"["violet f",["violet flower"]]"#, gate: pending),
        ])
        try await withSuggestionFields(server) { browser in
            browser.typed = "violet"
            try await waitFor { engineRows(browser) == ["violet fern"] }
            let before = server.requests.count
            browser.typed = "violet f"
            XCTAssertEqual(engineRows(browser), ["violet fern"])
            try await waitFor { server.requests.count == before + 1 }
            let cancelled = browser.suggestionDiagnostics.cancelled
            browser.prefs.engine = .bing
            browser.prefs.engine = .google
            XCTAssertTrue(engineRows(browser).isEmpty)
            XCTAssertEqual(browser.suggestionDiagnostics.cancelled, cancelled + 1)
            pending.signal()
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(browser.offers.map(\.key), ["violet f"])
        }
    }

    func testAShortcutsWordsStayLocalWhileOtherWordsAreAsked() async throws {
        let server = try LocalPageServer(["/cats": answer(#"["cats",["cats playing"]]"#)])
        try await withSuggestionFields(server) { browser in
            browser.prefs.keywords = [Keyword(keyword: "yt", template: "https://site.example/?q=%s")]
            let before = server.requests
            browser.typed = "yt cats"
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(server.requests, before, "a shortcut's words go to its site, not the engine")
            browser.typed = "cats"
            try await waitFor { engineRows(browser) == ["cats playing"] }
            XCTAssertEqual(server.requests, before + ["/cats"])
        }
    }

    func testASiteInTheFieldIsAskedOnlyWhenItIsYourEngine() async throws {
        let server = try LocalPageServer([
            "/violet": answer(#"["violet",["violet fern"]]"#),
            "/yt violet": answer(#"["yt violet",["yt violet fern"]]"#),
        ])
        try await withSuggestionFields(server) { browser in
            browser.prefs.keywords = [Keyword(keyword: "yt", template: "https://site.example/?q=%s")]
            let google = SearchSite(name: "Google", host: "google.com", template: "https://www.google.com/search?q=%s")
            let reddit = SearchSite(
                name: "Reddit",
                host: "reddit.com",
                template: "https://www.reddit.com/search/?q=%s"
            )
            browser.siteChip = google
            browser.typed = "yt violet"
            try await waitFor { engineRows(browser) == ["yt violet fern"] }
            XCTAssertEqual(server.requests.last, "/yt violet", "after a chip, a shortcut's word is only words")

            browser.typed = "violet"
            try await waitFor { engineRows(browser) == ["violet fern"] }
            let asked = server.requests
            browser.siteChip = reddit
            XCTAssertTrue(engineRows(browser).isEmpty, "one site's rows are no answer for another")
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(server.requests, asked, "words typed to Reddit never go to the engine")

            browser.prefs.engine = .duckduckgo
            browser.siteChip = google
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(server.requests, asked, "Google in the field isn't your engine")
        }
    }

    func testChangingTheSiteCancelsAPendingQuestionOnce() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(#"["violet",["violet fern"]]"#, gate: pending),
        ])
        try await withSuggestionFields(server) { browser in
            let before = server.requests.count
            browser.typed = "violet"
            try await waitFor { server.requests.count == before + 1 }
            let cancelled = browser.suggestionDiagnostics.cancelled
            browser.siteChip = SearchSite(name: "Other", host: "site.example", template: "https://site.example/?q=%s")
            XCTAssertEqual(browser.suggestionDiagnostics.cancelled, cancelled + 1)
            pending.signal()
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertEqual(browser.offers.map(\.key), ["violet"])
            XCTAssertEqual(server.requests.count, before + 1)
        }
    }

    func testClosingTheFieldCancelsAPendingQuestion() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(#"["violet",["violet fern"]]"#, gate: pending),
        ])
        try await withSuggestionFields(server) { browser in
            let before = server.requests.count
            browser.typed = "violet"
            try await waitFor { server.requests.count == before + 1 }
            let cancelled = browser.suggestionDiagnostics.cancelled
            browser.closeField()
            XCTAssertEqual(browser.suggestionDiagnostics.cancelled, cancelled + 1)
        }
    }

    func testFieldKeepsSiteHistoryFirstAndDeduplicatesEngineRows() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(
                #"["violet",["VIOLET FERN","violet vine","violet moss","violet leaf","violet seed","violet root","violet stem"]]"#,
                gate: pending
            ),
        ])
        try await withSuggestionFields(server) { browser in
            let site = SearchSite(name: "Google", host: "google.com", template: "https://www.google.com/search?q=%s")
            let trace = try XCTUnwrap(site.url(for: "violet fern"))
            browser.history.record(trace, title: "Synthetic search")
            browser.siteChip = site
            let requests = server.requests.count
            browser.typed = "violet"
            let local = browser.addressSession.offers
            XCTAssertEqual(local.map(\.key), ["violet", "violet fern"])
            try await waitFor { server.requests.count > requests }
            browser.walk(1)
            browser.walk(1)
            XCTAssertEqual(browser.picked, 1)
            let expected = ["violet vine", "violet moss", "violet leaf", "violet seed", "violet root"]
            pending.signal()
            try await waitFor { engineRows(browser) == expected }
            let ranking = SuggestionRanking(localKeys: local.map(\.key))
            XCTAssertEqual(
                engineRows(browser),
                ranking.replacementWords(from: ["VIOLET FERN"] + expected, picked: browser.addressSession.picked)
            )
            XCTAssertEqual(Array(browser.addressSession.offers.prefix(local.count)), local)
            XCTAssertEqual(browser.addressSession.picked, 1)
            XCTAssertEqual(browser.addressSession.offers.map(\.key), ["violet", "violet fern"] + expected)
            XCTAssertEqual(browser.offers.map(\.kind), [.search, .searched] + Array(repeating: .suggested, count: 5))
            XCTAssertEqual(browser.offers.last?.url, site.url(for: "violet root"))
            browser.typed = "violet f"
            XCTAssertEqual(browser.offers.map(\.key), ["violet f", "violet fern"])
            XCTAssertTrue(engineRows(browser).isEmpty, "cached words still exclude duplicate local keys")
        }
    }

    func testFieldUsesHistoryFromTheActiveSpace() async throws {
        let server = try LocalPageServer(["/violet": answer(#"["violet",["violet moss"]]"#)])
        try await withSuggestionFields(server) { browser in
            let inline = browser.editingInline
            let saved = browser.prefs.usesSpaces
            browser.prefs.usesSpaces = true
            defer { browser.prefs.usesSpaces = saved }
            let site = SearchSite(name: "Google", host: "google.com", template: "https://www.google.com/search?q=%s")
            let shared = browser.spaceID
            let sharedTrace = try XCTUnwrap(site.url(for: "violet fern"))
            browser.history.record(sharedTrace, title: "Shared sign-in search")
            browser.addSpace(named: "Separate fixture", sharesSignIns: false)
            let separate = browser.spaceID
            XCTAssertNotEqual(separate, shared)
            let separateTrace = try XCTUnwrap(site.url(for: "violet vine"))
            browser.history.record(separateTrace, title: "Separate sign-in search")
            browser.siteChip = site
            browser.typed = "violet"
            try await waitFor { engineRows(browser) == ["violet moss"] }
            XCTAssertEqual(browser.offers.map(\.key), ["violet", "violet vine", "violet moss"])

            browser.typed = ""
            browser.siteChip = nil
            browser.switchSpace(to: shared)
            browser.edit(inAddressLine: inline, floating: !inline)
            XCTAssertTrue(browser.fieldShowing)
            browser.siteChip = site
            browser.typed = "violet"
            try await waitFor { engineRows(browser) == ["violet moss"] }
            XCTAssertEqual(browser.offers.map(\.key), ["violet", "violet fern", "violet moss"])
        }
    }

    func testFieldUsesCustomEndpointOnlyWhenConfigured() async throws {
        let server = try LocalPageServer(["/violet": answer(#"["violet",["violet fern"]]"#)])
        try await withSuggestionFields(server) { browser in
            browser.prefs.engine = .custom
            browser.prefs.customEngine = template(server, prefix: "/search/")
            Store.settings.removeObject(forKey: "suggest.testURL")
            let before = server.requests
            let asked = browser.suggestionDiagnostics.asked
            for invalid in ["", "http://unrelated.example/?q=%s", "https://unrelated.example/"] {
                browser.prefs.customSuggest = invalid
                browser.typed = "violet"
                try await Task.sleep(for: .milliseconds(250))
                XCTAssertEqual(browser.suggestionDiagnostics.asked, asked)
                XCTAssertEqual(server.requests, before)
            }
            browser.prefs.customSuggest = template(server)
            browser.typed = "violet"
            try await waitFor { engineRows(browser) == ["violet fern"] }
            XCTAssertEqual(server.requests, before + ["/violet"])
            XCTAssertEqual(browser.offers.last?.url, server.url("/search/violet%20fern"))
        }
    }

    func testFieldRequestsFollowTheProfilesNetworkRoute() async throws {
        let server = try LocalPageServer([:])
        try await withSuggestionFields(server) { browser in
            let owner = BrowserProxy.owner(of: browser.profileID)
            let proxy = BrowserProxy.shared
            // Do not replace a relay or settings belonging to another test.
            XCTAssertEqual(proxy.value.mode, .system)
            XCTAssertNil(proxy.names[owner])
            guard proxy.value.mode == .system, proxy.names[owner] == nil else {
                return
            }
            followSuggestionProxy(server, owner: owner)
            defer { proxy.follow(nil, named: nil, set: nil, private: false, in: owner) { _ in } }
            let session = EngineSuggest.session(for: browser.profileID)
            XCTAssertEqual(session.configuration.proxyConfigurations.count, 1)
            let personal = EngineSuggest.session(for: Profile.personalID)
            XCTAssertEqual(session === personal, owner == Profile.personalID)
            XCTAssertFalse(session.configuration.httpShouldSetCookies)
            XCTAssertEqual(session.configuration.httpCookieAcceptPolicy, .never)
            XCTAssertNil(session.configuration.httpCookieStorage)
            XCTAssertNil(session.configuration.urlCredentialStorage)
            XCTAssertNil(session.configuration.urlCache)
            XCTAssertEqual(session.configuration.requestCachePolicy, .reloadIgnoringLocalCacheData)

            // The local proxy refuses the CONNECT before any TLS or search
            // request, so even an incorrect route cannot reach a provider.
            Store.settings.set("https://suggestions-fixture.invalid/complete?q=%s", forKey: "suggest.testURL")
            let before = server.requests.count
            browser.typed = "violet"
            try await waitFor {
                server.requests.dropFirst(before).contains {
                    server.header("Host", of: $0)?.contains("suggestions-fixture.invalid") == true
                }
            }
            XCTAssertEqual(browser.offers.first?.kind, .search)

            // With no test address, the field asks the chosen engine's own.
            // The route is known by now, and it doesn't fail over.
            guard session.configuration.proxyConfigurations.allSatisfy({ !$0.allowFailover }) else {
                return XCTFail("a direct connection could reach the provider")
            }
            Store.settings.removeObject(forKey: "suggest.testURL")
            browser.prefs.engine = .duckduckgo
            browser.typed = "violet fern"
            try await waitFor {
                server.requests.dropFirst(before).contains {
                    server.header("Host", of: $0)?.contains("duckduckgo.com") == true
                }
            }
        }
    }

    func testTwoWindowsRequestThroughTheirExtensionProxyOwners() async throws {
        let firstProxy = try LocalPageServer([:])
        let secondProxy = try LocalPageServer([:])
        try await withSuggestionField(firstProxy, inline: true) { first in
            try await withSuggestionField(secondProxy, inline: false) { second in
                let firstOwner = BrowserProxy.owner(of: first.profileID)
                let secondOwner = BrowserProxy.owner(of: second.profileID)
                let proxy = BrowserProxy.shared
                XCTAssertEqual(proxy.value.mode, .system)
                XCTAssertNil(proxy.names[firstOwner])
                XCTAssertNil(proxy.names[secondOwner])
                guard proxy.value.mode == .system,
                      proxy.names[firstOwner] == nil,
                      proxy.names[secondOwner] == nil else {
                    return
                }
                followSuggestionProxy(firstProxy, owner: firstOwner)
                if firstOwner != secondOwner {
                    followSuggestionProxy(secondProxy, owner: secondOwner)
                }
                defer {
                    for owner in Set([firstOwner, secondOwner]) {
                        proxy.follow(nil, named: nil, set: nil, private: false, in: owner) { _ in }
                    }
                }
                let firstSession = EngineSuggest.session(for: first.profileID)
                let secondSession = EngineSuggest.session(for: second.profileID)
                XCTAssertEqual(firstSession === secondSession, firstOwner == secondOwner)
                XCTAssertNotEqual(first.profileID, second.profileID)
                if ProcessInfo.processInfo.environment["SEARCH_TEST_SEPARATE_EXTENSIONS"] == "1" {
                    XCTAssertNotEqual(firstOwner, secondOwner)
                }
                Store.settings.set("https://first-suggestion.invalid/?q=%s", forKey: "suggest.testURL")
                first.typed = "violet"
                try await waitFor {
                    firstProxy.requests
                        .contains { firstProxy.header("Host", of: $0)?.contains("first-suggestion.invalid") == true }
                }
                Store.settings.set("https://second-suggestion.invalid/?q=%s", forKey: "suggest.testURL")
                second.typed = "violet"
                let route = firstOwner == secondOwner ? firstProxy : secondProxy
                try await waitFor {
                    route.requests
                        .contains { route.header("Host", of: $0)?.contains("second-suggestion.invalid") == true }
                }
                XCTAssertFalse(
                    secondProxy.requests
                        .contains { secondProxy.header("Host", of: $0)?.contains("first-suggestion.invalid") == true }
                )
                XCTAssertEqual(first.offers.first?.key, "violet")
                XCTAssertEqual(second.offers.first?.key, "violet")
            }
        }
    }

    func testFieldKeepsLocalRowsAfterMalformedTimeoutAndRedirectReplies() async throws {
        let blocked = DispatchSemaphore(value: 0)
        defer { blocked.signal() }
        let server = try LocalPageServer([
            "/malformed": answer("not JSON"),
            "/slow": answer(#"["slow",["slow fern"]]"#, gate: blocked),
            "/redirect": .init(status: "302 Found", type: "text/plain", body: "", headers: ["Location": "/forwarded"]),
            "/forwarded": answer(#"["redirect",["redirect fern"]]"#),
        ])
        try await withSuggestionFields(server) { browser in
            for words in ["malformed", "slow", "redirect"] {
                let before = server.requests.count
                let timeouts = browser.suggestionDiagnostics.tooSlow
                browser.typed = words
                let local = browser.offers
                XCTAssertEqual(local.first?.kind, .search)
                try await waitFor { server.requests.count > before }
                if words == "slow" {
                    try await waitFor { browser.suggestionDiagnostics.tooSlow == timeouts + 1 }
                    blocked.signal()
                } else {
                    try await Task.sleep(for: .milliseconds(300))
                }
                XCTAssertEqual(browser.offers, local)
                XCTAssertEqual(server.requests.dropFirst(before), ["/\(words)"])
            }
        }
    }

    func testDismissingTheFieldWhileAReplyIsPendingKeepsItClosed() async throws {
        let pending = DispatchSemaphore(value: 0)
        defer { pending.signal() }
        let server = try LocalPageServer([
            "/violet": answer(#"["violet",["violet fern"]]"#, gate: pending),
        ])
        try await withSuggestionFields(server) { browser in
            let before = server.requests.count
            browser.typed = "violet"
            try await waitFor { server.requests.count == before + 1 }
            browser.dismiss()
            pending.signal()
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertFalse(browser.fieldShowing)
            XCTAssertTrue(browser.typed.isEmpty)
            XCTAssertTrue(browser.offers.isEmpty)
        }
    }

    private func followSuggestionProxy(_ server: LocalPageServer, owner: UUID) {
        let rules = [
            "mode": "fixed_servers",
            "rules": ["singleProxy": ["host": "127.0.0.1", "port": Int(server.port)]],
        ] as NSDictionary
        BrowserProxy.shared.follow(
            "suggestion-fixture",
            named: "Suggestion fixture",
            set: rules,
            private: false,
            in: owner
        ) {
            XCTFail($0)
        }
    }

    private func withSuggestionFields(
        _ server: LocalPageServer,
        _ body: (Browser) async throws -> Void
    ) async throws {
        for inline in [true, false] {
            try await withSuggestionField(server, inline: inline, body)
        }
    }

    private func withSuggestionField(
        _ server: LocalPageServer,
        inline: Bool,
        _ body: (Browser) async throws -> Void
    ) async throws {
        _ = NSApplication.shared
        let profile = Profiles.shared.add(named: "Suggestion fixture")
        var record = WindowRecord()
        record.space = profile.home
        let browser = Browser(record: record)
        let prefs = browser.prefs
        let endpoint = Store.settings.object(forKey: "suggest.testURL")
        let currentSpace = Store.settings.object(forKey: "space.current")
        let saved = (prefs.engine, prefs.customEngine, prefs.customSuggest, prefs.engineSuggests, prefs.keywords)
        let fieldSaved = (prefs.commandBar, prefs.arcTabPopup, prefs.returnTakesTop)
        defer {
            browser.typed = ""
            browser.siteChip = nil
            browser.closeAll()
            (prefs.engine, prefs.customEngine, prefs.customSuggest, prefs.engineSuggests, prefs.keywords) = saved
            (prefs.commandBar, prefs.arcTabPopup, prefs.returnTakesTop) = fieldSaved
            Store.settings.set(endpoint, forKey: "suggest.testURL")
            Profiles.shared.delete(profile.id)
            Store.settings.set(currentSpace, forKey: "space.current")
        }
        Store.settings.set(template(server), forKey: "suggest.testURL")
        prefs.engine = .google
        prefs.engineSuggests = true
        prefs.keywords = []
        prefs.commandBar = false
        prefs.arcTabPopup = false
        prefs.returnTakesTop = false
        browser.newTab()
        let tab = try XCTUnwrap(browser.active)
        tab.go(to: try XCTUnwrap(URL(string: "about:blank")))
        browser.edit(inAddressLine: inline, floating: !inline)
        XCTAssertTrue(browser.fieldShowing)
        XCTAssertEqual(browser.editingInline, inline)
        XCTAssertEqual(browser.profileID, profile.id)
        try await body(browser)
    }

    private func template(_ server: LocalPageServer, prefix: String = "/") -> String {
        server.url(prefix).absoluteString + "%s"
    }

    private func answer(_ body: String, gate: DispatchSemaphore? = nil) -> LocalPageServer.Page {
        .init(type: "application/json", body: body, beforeHeaders: gate)
    }

    private func engineRows(_ browser: Browser) -> [String] {
        browser.offers.filter { $0.kind == .suggested }.map(\.key)
    }

    private func waitFor(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        try XCTUnwrap(condition() ? () : nil, "Timed out waiting for fixture", file: file, line: line)
    }
}

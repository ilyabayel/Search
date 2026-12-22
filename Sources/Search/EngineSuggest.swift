import Foundation

/// Settings › General › Suggestions from your search engine (idea 347): the
/// words your engine thinks you are typing, under the field's own rows.
/// Off unless turned on, because it means what you type leaves the Mac as
/// you type it. Never from a private tab, and never for something that
/// looks like an address, a file, an email or a key: those are sent nowhere,
/// whatever the switch says.
enum EngineSuggest {
    /// How long typing has to pause before a question goes out.
    static let pause: Duration = .milliseconds(120)
    /// An answer later than this is no use to someone typing.
    static let patience: TimeInterval = 0.8
    /// At most this many rows from the engine.
    static let most = 6

    /// Where each engine answers, OpenSearch's JSON ["words", ["…", …]],
    /// each checked with a real request on 20 Oct 2026. A custom engine has
    /// none we could know unless one is given in Settings › Browsing ›
    /// Search with (`custom`), and shows nothing until then.
    static func endpoint(for engine: Engine, custom: String = "") -> String? {
        switch engine {
        case .google:
            return "https://suggestqueries.google.com/complete/search?client=firefox&q=%s"
        case .duckduckgo:
            return "https://duckduckgo.com/ac/?q=%s&type=list"
        case .bing:
            return "https://www.bing.com/osjson.aspx?query=%s"
        case .ecosia:
            return "https://ac.ecosia.org/autocomplete?q=%s&type=list"
        case .startpage:
            return "https://www.startpage.com/osuggestions?q=%s"
        case .kagi:
            return "https://kagi.com/api/autosuggest?q=%s"
        case .brave:
            return "https://search.brave.com/api/suggest?q=%s"
        case .qwant:
            return "https://api.qwant.com/api/suggest/?q=%s&client=opensearch"
        case .custom:
            return customEndpoint(custom)
        }
    }

    /// A custom engine's address as given in Settings, when it is one the
    /// field may ask: https, and with %s where the words go. Empty, or
    /// anything else, and it has no suggestions. In a test run this Mac's
    /// fake engine on loopback is allowed too, as the test address is.
    private static func customEndpoint(_ custom: String) -> String? {
        let written = Engine.written(custom)
        guard Engine.accepts(written) else {
            return nil
        }
        if written.lowercased().hasPrefix("https://") {
            return written
        }
        guard Store.testing,
              written.lowercased().hasPrefix("http://"),
              let host = URLComponents(string: written.replacingOccurrences(of: "%s", with: "x"))?.host?.lowercased(),
              QueryPolicy.Endpoint.isTestHost(host)
        else {
            return nil
        }
        return written
    }

    /// The question for these words, or nil when there is nowhere to ask.
    /// Only ever https — except, in a test run, a fake engine on this Mac
    /// (`suggest.testURL`, or a custom engine's own address, in the test
    /// world's settings).
    static func url(for words: String, engine: Engine, custom: String = "", test: String? = nil) -> URL? {
        requestEndpoint(for: engine, custom: custom, test: test)?.url(for: words)
    }

    static func requestEndpoint(for engine: Engine, custom: String, test: String?) -> QueryPolicy.Endpoint? {
        guard let template = test ?? endpoint(for: engine, custom: custom) else {
            return nil
        }
        return QueryPolicy.Endpoint(
            template: template,
            allowsLoopbackHTTP: test != nil || (engine == .custom && Store.testing)
        )
    }

    /// The fake engine a test run asks instead, if it set one. Never read
    /// outside a test run.
    static var testEndpoint: String? {
        guard Store.testing,
              let text = Store.settings.string(forKey: "suggest.testURL"),
              !text.isEmpty else {
            return nil
        }
        return text
    }

    /// Whether the field's text is safe to send, using the same rule as QueryPolicy.
    static func sendable(_ typed: String) -> Bool {
        QueryPolicy.sendable(typed, isAddress: Address.url(from: typed) != nil)
    }

    /// The words in an OpenSearch answer, ["what was asked", ["one", "two"]]:
    /// trimmed, each once, none the same as what was typed, at most `most`.
    static func parse(_ data: Data, asked: String) -> [String] {
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [Any],
              top.count >= 2,
              let words = top[1] as? [Any]
        else {
            return []
        }
        let typed = asked.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var seen: Set<String> = [typed]
        var out: [String] = []
        for case let word as String in words {
            let clean = word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty,
                  clean.count <= 200,
                  !clean.contains(where: \.isNewline),
                  seen.insert(clean.lowercased()).inserted
            else {
                continue
            }
            out.append(clean)
            if out.count == most {
                break
            }
        }
        return out
    }

    /// One session for every question: nothing kept on disk, no cookies
    /// either way, no credentials, no cache, no referrer (a session's
    /// requests carry none), and a short timeout.
    @MainActor static func session(for profile: UUID) -> URLSession {
        ProxyNetwork.kept("suggestions", for: profile) { made(for: profile) }
    }

    @MainActor private static func made(for profile: UUID) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = patience
        configuration.timeoutIntervalForResource = patience
        configuration.httpMaximumConnectionsPerHost = 2
        // What you type goes to the engine the way a page would, or a proxy
        // would be given every word of every address bar question.
        ProxyNetwork.stamp(configuration, for: profile)
        return URLSession(configuration: configuration, delegate: NoRedirects.shared, delegateQueue: nil)
    }

    /// An engine that answers by sending us somewhere else isn't followed
    /// there: the words would go to a host nobody picked.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        static let shared = NoRedirects()
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            // Never a password: only the server's own certificate is judged.
            if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
                completionHandler(.performDefaultHandling, nil)
            } else {
                completionHandler(.cancelAuthenticationChallenge, nil)
            }
        }
    }
}

/// One question at a time: each new one waits out the pause and cancels
/// the one before, so an answer to "coff" never lands on "coffee".
@MainActor
final class EngineSuggester {
    private var task: Task<Void, Never>?
    /// Which question is the latest, so one that finished late doesn't
    /// forget the one after it.
    private var round = 0
    /// For a test run's `bench suggest`: questions sent, let go of, too slow.
    private(set) var asked = 0
    private(set) var cancelled = 0
    private(set) var tooSlow = 0

    func ask(_ url: URL, words: String, profile: UUID, then answer: @escaping @MainActor ([String]) -> Void) {
        stop()
        round += 1
        let mine = round
        task = Task { [weak self] in
            defer {
                if let self, self.round == mine {
                    self.task = nil
                }
            }
            do {
                try await Task.sleep(for: EngineSuggest.pause)
            } catch {
                return
            }
            self?.asked += 1
            var request = URLRequest(
                url: url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: EngineSuggest.patience
            )
            request.httpShouldHandleCookies = false
            request.setValue("application/json, text/javascript;q=0.9", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await EngineSuggest.session(for: profile).data(for: request)
                guard !Task.isCancelled, let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    return
                }
                let words = EngineSuggest.parse(data, asked: words)
                guard !Task.isCancelled else {
                    return
                }
                answer(words)
            } catch let error as URLError where error.code == .timedOut {
                self?.tooSlow += 1
            } catch {}
        }
    }

    /// Nothing is waiting any more: the field emptied, or went away, or what
    /// is in it isn't to be sent.
    func stop() {
        guard let task else {
            return
        }
        task.cancel()
        cancelled += 1
        self.task = nil
    }
}

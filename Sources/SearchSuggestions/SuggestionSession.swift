import Foundation

/// One window's suggestion requests. The field supplies snapshots of its
/// current input and selection and remains responsible for the visible rows.
@MainActor
package final class SuggestionSession {
    static let debounce: Duration = .milliseconds(120)
    /// An answer later than this is no use to someone typing.
    package nonisolated static let timeoutInterval: TimeInterval = 0.8
    static let timeout: Duration = .seconds(timeoutInterval)

    package struct Context: Equatable {
        let profile: UUID
        let space: UUID
        let engine: String
        let engineTemplate: String
        let endpoint: QueryPolicy.Endpoint?
        let siteHost: String?
        let siteTemplate: String?

        package init(
            profile: UUID,
            space: UUID,
            engine: String,
            engineTemplate: String,
            endpoint: QueryPolicy.Endpoint?,
            siteHost: String?,
            siteTemplate: String?
        ) {
            self.profile = profile
            self.space = space
            self.engine = engine
            self.engineTemplate = engineTemplate
            self.endpoint = endpoint
            self.siteHost = siteHost
            self.siteTemplate = siteTemplate
        }
    }

    package struct Input: Equatable {
        let text: String
        let context: Context?
        package let question: URL?

        package init(
            policy: QueryPolicy,
            context: @autoclosure () -> Context,
            isAddress: @autoclosure () -> Bool,
            matchesShortcut: @autoclosure () -> Bool,
            host: (_ template: String) -> String?,
            expand: QueryPolicy.Expand
        ) {
            // Resolve engine configuration only if the existing eligibility
            // policy needs it. Off and private fields are the common paths.
            var captured: Context?
            func configuration() -> Context {
                if let captured {
                    return captured
                }
                let value = context()
                captured = value
                return value
            }
            text = policy.typed
            question = policy.question(
                isAddress: isAddress(),
                matchesShortcut: matchesShortcut(),
                engineHost: host(configuration().engineTemplate),
                endpoint: configuration().endpoint,
                expand: expand
            )
            self.context = question == nil ? nil : captured
        }
    }

    package struct Field {
        let input: Input
        let localKeys: [String]
        let picked: Int?

        package init(input: Input, localKeys: [String], picked: Int?) {
            self.input = input
            self.localKeys = localKeys
            self.picked = picked
        }
    }

    package struct Request: Equatable {
        package let url: URL
        package let words: String
        package let profile: UUID
    }

    package enum Reply {
        case answer([String])
        case failed
        case timedOut
    }

    /// A copy of the counters. Only the session can change its own.
    package struct Diagnostics {
        package fileprivate(set) var asked = 0
        package fileprivate(set) var cancelled = 0
        package fileprivate(set) var tooSlow = 0
    }

    package typealias Cancel = @MainActor @Sendable () -> Void
    // Both operations deliver their callbacks asynchronously on MainActor.
    package typealias Transport = @MainActor (Request, @escaping @MainActor (Reply) -> Void) -> Cancel
    package typealias Schedule = @MainActor (Duration, @escaping @MainActor () -> Void) -> Cancel

    private let request: Transport
    private let schedule: Schedule
    package private(set) var diagnostics = Diagnostics()
    private var cached: (context: Context, words: [String])?
    private var pending: UUID?
    private var cancelDelay: Cancel?
    private var cancelRequest: Cancel?
    private var cancelTimeout: Cancel?

    package init(request: @escaping Transport, schedule: Schedule? = nil) {
        self.request = request
        self.schedule = schedule ?? Self.schedule
    }

    deinit {
        // Window retirement normally ends the session synchronously. If its
        // owner is released unexpectedly, the cancellation handles are safe
        // to pass back to MainActor without retaining the session.
        let delay = cancelDelay
        let request = cancelRequest
        let timeout = cancelTimeout
        if delay != nil || request != nil || timeout != nil {
            Task { @MainActor in
                delay?()
                request?()
                timeout?()
            }
        }
    }

    /// Return relevant cached words immediately, then publish a replacement
    /// only if this request still belongs to the field when it completes.
    package func update(
        _ field: Field,
        current: @escaping @MainActor () -> Field?,
        replace: @escaping @MainActor ([String]) -> Void
    ) -> [String] {
        let input = field.input
        guard let url = input.question, let context = input.context else {
            end()
            return []
        }
        cancelPending()
        if cached?.context != context {
            cached = nil
        }
        let words = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = UUID()
        pending = id
        cancelDelay = schedule(Self.debounce) { [weak self] in
            guard let self, pending == id else {
                return
            }
            guard current()?.input == input else {
                end()
                return
            }
            cancelDelay = nil
            diagnostics.asked += 1
            cancelTimeout = schedule(Self.timeout) { [weak self] in
                self?.timedOut(id)
            }
            cancelRequest = request(Request(
                url: url,
                words: words,
                profile: context.profile
            )) { [weak self] reply in
                self?.receive(reply, id: id, input: input, current: current, replace: replace)
            }
        }
        return SuggestionRanking(localKeys: field.localKeys).retainedWords(for: words, previous: cached?.words ?? [])
    }

    package func end() {
        cancelPending()
        cached = nil
    }

    private func receive(
        _ reply: Reply,
        id: UUID,
        input: Input,
        current: () -> Field?,
        replace: ([String]) -> Void
    ) {
        guard pending == id else {
            return
        }
        finishPending()
        guard let field = current(), field.input == input, let context = input.context else {
            end()
            return
        }
        switch reply {
        case let .answer(words):
            let ranking = SuggestionRanking(localKeys: field.localKeys)
            guard let replacement = ranking.replacementWords(from: words, picked: field.picked) else {
                return
            }
            cached = (context, words)
            replace(replacement)
        case .failed:
            break
        case .timedOut:
            diagnostics.tooSlow += 1
        }
    }

    private func timedOut(_ id: UUID) {
        guard pending == id else {
            return
        }
        let cancel = cancelRequest
        finishPending()
        diagnostics.tooSlow += 1
        cancel?()
    }

    private func cancelPending() {
        guard pending != nil else {
            return
        }
        let delay = cancelDelay
        let request = cancelRequest
        finishPending()
        diagnostics.cancelled += 1
        delay?()
        request?()
    }

    private func finishPending() {
        pending = nil
        cancelDelay = nil
        cancelRequest = nil
        cancelTimeout?()
        cancelTimeout = nil
    }

    private static func schedule(_ duration: Duration, action: @escaping @MainActor () -> Void) -> Cancel {
        let task = Task {
            do {
                try await Task.sleep(for: duration)
                action()
            } catch {}
        }
        return { task.cancel() }
    }
}

import Foundation

/// One window's suggestion requests. The field supplies snapshots of its
/// current input and selection and remains responsible for the visible rows.
@MainActor
final class SuggestionSession {
    static let debounce: Duration = .milliseconds(120)
    nonisolated static let timeoutInterval: TimeInterval = 0.8
    static let timeout: Duration = .seconds(timeoutInterval)

    struct Context: Equatable {
        let profile: UUID
        let space: UUID
        let engine: String
        let engineTemplate: String
        let endpoint: QueryPolicy.Endpoint?
        let siteHost: String?
        let siteTemplate: String?
    }

    struct Input: Equatable {
        let text: String
        let context: Context?
        let question: URL?

        init(
            policy: QueryPolicy,
            context: @autoclosure () -> Context,
            isAddress: @autoclosure () -> Bool,
            matchesShortcut: @autoclosure () -> Bool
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
                engineHost: Engine.bareHost(of: configuration().engineTemplate),
                endpoint: configuration().endpoint
            )
            self.context = question == nil ? nil : captured
        }
    }

    struct Field {
        let input: Input
        let localKeys: [String]
        let picked: Int?
    }

    struct Request: Equatable {
        let url: URL
        let words: String
        let profile: UUID
    }

    enum Reply {
        case answer([String])
        case failed
        case timedOut
    }

    struct Diagnostics {
        var asked = 0
        var cancelled = 0
        var tooSlow = 0
    }

    typealias Cancel = @MainActor @Sendable () -> Void
    // Both operations deliver their callbacks asynchronously on MainActor.
    typealias Transport = @MainActor (Request, @escaping @MainActor (Reply) -> Void) -> Cancel
    typealias Schedule = @MainActor (Duration, @escaping @MainActor () -> Void) -> Cancel

    private let request: Transport
    private let schedule: Schedule
    private(set) var diagnostics = Diagnostics()
    private var cached: (context: Context, words: [String])?
    private var pending: UUID?
    private var cancelDelay: Cancel?
    private var cancelRequest: Cancel?
    private var cancelTimeout: Cancel?

    init(request: @escaping Transport, schedule: Schedule? = nil) {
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
    func update(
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

    func end() {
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

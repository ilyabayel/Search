import Foundation
import XCTest
@testable import Search

@MainActor
final class SuggestionSessionTests: XCTestCase {
    func testOnlyTheNewestIdenticalQueryCanReplaceRows() {
        for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            let fixture = Fixture()
            for text in ["violet", "moss", "violet"] {
                fixture.update(text)
                fixture.advance(.milliseconds(120))
            }
            let answers = [["violet old"], ["moss green"], ["violet new"]]
            var expected = ["violet"]
            for index in order {
                fixture.reply(index, answers[index])
                if index == 2 {
                    expected = ["violet", "violet new"]
                }
                XCTAssertEqual(fixture.rows, expected, "Delivery order: \(order)")
            }
            XCTAssertEqual(fixture.session.diagnostics.asked, 3)
            XCTAssertEqual(fixture.session.diagnostics.cancelled, 2)
            XCTAssertEqual(fixture.cancelledRequests, [0, 1])
        }
    }

    func testDebounceAndTimeoutBoundaries() {
        let fixture = Fixture()
        fixture.update("violet")
        fixture.advance(.milliseconds(119))
        XCTAssertTrue(fixture.requests.isEmpty)
        fixture.update("violet f")
        XCTAssertEqual(fixture.session.diagnostics.cancelled, 1)
        fixture.advance(.milliseconds(119))
        XCTAssertTrue(fixture.requests.isEmpty)
        fixture.advance(.milliseconds(1))
        XCTAssertEqual(fixture.requests.map(\.words), ["violet f"])
        XCTAssertEqual(fixture.session.diagnostics.asked, 1)
        fixture.advance(.milliseconds(799))
        XCTAssertEqual(fixture.session.diagnostics.tooSlow, 0)
        fixture.advance(.milliseconds(1))
        XCTAssertEqual(fixture.session.diagnostics.tooSlow, 1)
        XCTAssertEqual(fixture.cancelledRequests, [0])
        fixture.reply(0, ["violet fern"])
        XCTAssertEqual(fixture.rows, ["violet f"])
        fixture.end()
        XCTAssertEqual(fixture.session.diagnostics.cancelled, 1)
        fixture.update("moss")
        fixture.advance(.milliseconds(919))
        fixture.reply(1, ["moss green"])
        fixture.advance(.milliseconds(1))
        XCTAssertEqual(fixture.rows, ["moss", "moss green"])
        XCTAssertEqual(fixture.session.diagnostics.tooSlow, 1)
    }

    func testContextChangesRejectPendingAnswersAndInvalidateCachedPrefixes() {
        let changes: [(Fixture) -> Void] = [
            { $0.engine = "bing" },
            { $0.endpoint = "https://other.example/?q=%s" },
            { $0.destination = "https://other.example/?q=%s" },
            { $0.siteHost = "search.example"
                $0.siteTemplate = "https://search.example/site?q=%s" },
            { $0.spaceOverride = UUID() },
            { $0.isPrivate = true },
            { $0.isTabSwitcher = true },
            { $0.enabled = false },
        ]
        for change in changes {
            let fixture = Fixture()
            fixture.update("violet")
            fixture.advance(.milliseconds(120))
            fixture.reply(0, ["violet fern"])
            fixture.update("violet")
            XCTAssertEqual(fixture.rows, ["violet", "violet fern"])
            fixture.advance(.milliseconds(120))
            change(fixture)
            fixture.update("violet")
            XCTAssertEqual(fixture.rows, ["violet"])
            fixture.reply(1, ["violet old"])
            XCTAssertEqual(fixture.rows, ["violet"])
            fixture.advance(.milliseconds(120))
            if fixture.requests.count == 3 {
                fixture.reply(2, ["violet new"])
                XCTAssertEqual(fixture.rows, ["violet", "violet new"])
            } else {
                XCTAssertTrue(fixture.isPrivate || fixture.isTabSwitcher || !fixture.enabled)
            }
        }
    }

    func testRechecksCurrentContextBeforeDispatchAndDelivery() {
        let fixture = Fixture()
        fixture.update("violet")
        fixture.isPrivate = true
        fixture.advance(.milliseconds(120))
        XCTAssertTrue(fixture.requests.isEmpty)
        fixture.isPrivate = false
        fixture.update("violet")
        fixture.advance(.milliseconds(120))
        fixture.engine = "bing"
        fixture.reply(0, ["violet old"])
        XCTAssertEqual(fixture.rows, ["violet"])
    }

    func testEndReopenAndRetireAreIndependentOfAnotherWindow() {
        let first = Fixture()
        let second = Fixture()
        second.endpoint = "https://another.example/?q=%s"
        first.update("violet")
        second.update("violet")
        first.advance(.milliseconds(120))
        second.advance(.milliseconds(120))
        XCTAssertEqual(first.requests.first?.profile, first.profile)
        XCTAssertEqual(second.requests.first?.profile, second.profile)
        XCTAssertNotEqual(first.profile, second.profile)
        XCTAssertEqual(first.requests.first?.url.absoluteString, "https://suggest.example/?q=violet")
        XCTAssertEqual(second.requests.first?.url.absoluteString, "https://another.example/?q=violet")
        first.end()
        first.end()
        XCTAssertEqual(first.session.diagnostics.cancelled, 1)
        first.update("violet")
        first.advance(.milliseconds(120))
        first.reply(0, ["violet old"])
        XCTAssertEqual(first.rows, ["violet"])
        first.end()
        first.end()
        first.reply(1, ["violet retired"])
        XCTAssertTrue(first.rows.isEmpty)
        XCTAssertEqual(first.session.diagnostics.cancelled, 2)
        second.reply(0, ["violet other"])
        XCTAssertEqual(second.rows, ["violet", "violet other"])
        XCTAssertEqual(second.session.diagnostics.cancelled, 0)
    }

    func testLatestSelectionAndLocalKeysWinAndFailuresKeepRowsUsable() {
        let fixture = Fixture()
        fixture.update("violet")
        fixture.advance(.milliseconds(120))
        fixture.reply(0, ["violet fern", "violet moss"])
        fixture.update("violet f")
        XCTAssertEqual(fixture.rows, ["violet f", "violet fern"])
        fixture.advance(.milliseconds(120))
        fixture.picked = 1
        fixture.reply(1, ["violet flower"])
        XCTAssertEqual(fixture.rows, ["violet f", "violet fern"])
        XCTAssertEqual(fixture.picked, 1)
        fixture.update("violet")
        fixture.advance(.milliseconds(120))
        fixture.localKeys = ["violet", "VIOLET FERN"]
        fixture.rows = fixture.localKeys
        fixture.picked = 1
        fixture.reply(2, ["violet fern", "violet flower"])
        XCTAssertEqual(fixture.rows, ["violet", "VIOLET FERN", "violet flower"])
        fixture.update("moss")
        fixture.advance(.milliseconds(120))
        fixture.fail(3)
        XCTAssertEqual(fixture.rows, ["moss"])
        fixture.advance(.seconds(1))
        XCTAssertEqual(fixture.session.diagnostics.tooSlow, 0)
    }
}

@MainActor
private final class Fixture {
    struct Scheduled {
        let id: UUID
        let due: Duration
        let action: @MainActor () -> Void
    }

    private var time: Duration = .zero
    private var scheduled: [Scheduled] = []
    private(set) var requests: [SuggestionSession.Request] = []
    private var replies: [@MainActor (SuggestionSession.Reply) -> Void] = []
    private(set) var cancelledRequests: [Int] = []
    let profile = UUID()
    let space = UUID()
    var engine = "google"
    var siteHost: String?
    var siteTemplate: String?
    var spaceOverride: UUID?
    var isPrivate = false
    var isTabSwitcher = false
    var enabled = true
    var endpoint = "https://suggest.example/?q=%s"
    var destination = "https://search.example/?q=%s"
    var text = ""
    var rows: [String] = []
    var localKeys: [String] = []
    var picked: Int?
    var showing = true

    lazy var session = SuggestionSession(request: { [weak self] question, reply in
        guard let self else {
            return {}
        }
        let index = requests.count
        requests.append(question)
        replies.append(reply)
        return { [weak self] in self?.cancelledRequests.append(index) }
    }, schedule: { [weak self] delay, action in
        guard let self else {
            return {}
        }
        let id = UUID()
        scheduled.append(Scheduled(id: id, due: time + delay, action: action))
        return { [weak self] in self?.scheduled.removeAll { $0.id == id } }
    })

    func update(_ text: String) {
        self.text = text
        localKeys = [text]
        rows = self.localKeys
        picked = nil
        showing = true
        let retained = session.update(field) { [weak self] in
            guard let self, showing else {
                return nil
            }
            return field
        } replace: { [weak self] words in
            guard let self else {
                return
            }
            rows = self.localKeys + words
        }
        rows += retained
    }

    func end() {
        showing = false
        rows = []
        session.end()
    }

    func advance(_ duration: Duration) {
        let target = time + duration
        while let next = scheduled.min(by: { $0.due < $1.due }), next.due <= target {
            time = next.due
            scheduled.removeAll { $0.id == next.id }
            next.action()
        }
        time = target
    }

    func reply(_ index: Int, _ words: [String]) {
        replies[index](.answer(words))
    }

    func fail(_ index: Int) {
        replies[index](.failed)
    }

    private var field: SuggestionSession.Field {
        let context = SuggestionSession.Context(
            profile: profile,
            space: spaceOverride ?? space,
            engine: engine,
            engineTemplate: destination,
            endpoint: .init(template: endpoint, allowsLoopbackHTTP: false),
            siteHost: siteHost,
            siteTemplate: siteTemplate
        )
        let policy = QueryPolicy(
            typed: text,
            enabled: enabled,
            isPrivate: isPrivate,
            isTabSwitcher: isTabSwitcher,
            siteHost: siteHost
        )
        return SuggestionSession.Field(
            input: .init(policy: policy, context: context, isAddress: false, matchesShortcut: false),
            localKeys: localKeys,
            picked: picked
        )
    }
}

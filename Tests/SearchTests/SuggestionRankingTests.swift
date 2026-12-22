import XCTest
@testable import Search

final class SuggestionRankingTests: XCTestCase {
    func testPendingWordsMatchThePrefixAndExcludeLocalKeys() {
        let ranking = SuggestionRanking(localKeys: ["violet f", "violet fern"])
        XCTAssertEqual(
            ranking.retainedWords(
                for: "Violet F",
                previous: ["VIOLET FERN", "violet moss", "violet flower", "VIOLET F", "violet field"]
            ),
            ["violet flower", "violet field"]
        )
        XCTAssertEqual(
            SuggestionRanking(localKeys: []).retainedWords(
                for: "violet fern",
                previous: ["Violet Fern", "violet fern leaf"]
            ),
            ["violet fern leaf"]
        )
    }

    func testCompletedWordsKeepProviderOrderAfterLocalRows() {
        let ranking = SuggestionRanking(localKeys: ["violet", "violet fern"])
        let answer = ["VIOLET FERN", "violet vine", "violet moss", "violet leaf", "violet seed", "violet root"]
        let expected = ["violet vine", "violet moss", "violet leaf", "violet seed", "violet root"]
        XCTAssertEqual(ranking.replacementWords(from: answer, picked: nil), expected)
        XCTAssertEqual(ranking.replacementWords(from: answer, picked: 1), expected)
        XCTAssertNil(ranking.replacementWords(from: answer, picked: 2))
    }

    func testSelectionAtDeliveryDeterminesWhetherToReplaceEngineRows() {
        let ranking = SuggestionRanking(localKeys: ["violet f"])
        let previous = ["violet fern", "violet moss", "violet vine", "violet leaf", "violet seed", "violet root"]
        XCTAssertEqual(ranking.retainedWords(for: "violet f", previous: previous), ["violet fern"])
        let answer = ["violet flower"]
        XCTAssertEqual(ranking.replacementWords(from: answer, picked: nil), answer)
        XCTAssertNil(ranking.replacementWords(from: answer, picked: 1))
        XCTAssertEqual(ranking.replacementWords(from: answer, picked: 0), answer)
    }

    func testDisplayLimitIsAppliedAfterFilteringAndEmptyReplyClearsEngineRows() {
        let ranking = SuggestionRanking(localKeys: ["violet"])
        let answer = ["VIOLET", "one", "two", "three", "four", "five", "six", "seven"]
        XCTAssertEqual(
            ranking.replacementWords(from: answer, picked: nil),
            ["one", "two", "three", "four", "five", "six"]
        )
        XCTAssertEqual(ranking.replacementWords(from: [], picked: nil), [])
        XCTAssertNil(ranking.replacementWords(from: [], picked: 1))
    }
}

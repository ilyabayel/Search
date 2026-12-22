import SearchSuggestions
import Testing

struct SuggestionRankingTests {
    @Test func pendingWordsMatchThePrefixAndExcludeLocalKeys() {
        let ranking = SuggestionRanking(localKeys: ["violet f", "violet fern"])
        #expect(ranking.retainedWords(
            for: "Violet F",
            previous: ["VIOLET FERN", "violet moss", "violet flower", "VIOLET F", "violet field"]
        ) == ["violet flower", "violet field"])
        #expect(SuggestionRanking(localKeys: []).retainedWords(
            for: "violet fern",
            previous: ["Violet Fern", "violet fern leaf"]
        ) == ["violet fern leaf"])
    }

    @Test func completedWordsKeepProviderOrderAfterLocalRows() {
        let ranking = SuggestionRanking(localKeys: ["violet", "violet fern"])
        let answer = ["VIOLET FERN", "violet vine", "violet moss", "violet leaf", "violet seed", "violet root"]
        let expected = ["violet vine", "violet moss", "violet leaf", "violet seed", "violet root"]
        #expect(ranking.replacementWords(from: answer, picked: nil) == expected)
        #expect(ranking.replacementWords(from: answer, picked: 1) == expected)
        #expect(ranking.replacementWords(from: answer, picked: 2) == nil)
    }

    @Test func selectionAtDeliveryDeterminesWhetherToReplaceEngineRows() {
        let ranking = SuggestionRanking(localKeys: ["violet f"])
        let previous = ["violet fern", "violet moss", "violet vine", "violet leaf", "violet seed", "violet root"]
        #expect(ranking.retainedWords(for: "violet f", previous: previous) == ["violet fern"])
        let answer = ["violet flower"]
        #expect(ranking.replacementWords(from: answer, picked: nil) == answer)
        #expect(ranking.replacementWords(from: answer, picked: 1) == nil)
        #expect(ranking.replacementWords(from: answer, picked: 0) == answer)
    }

    @Test func displayLimitIsAppliedAfterFilteringAndEmptyReplyClearsEngineRows() {
        let ranking = SuggestionRanking(localKeys: ["violet"])
        let answer = ["VIOLET", "one", "two", "three", "four", "five", "six", "seven"]
        #expect(ranking.replacementWords(from: answer, picked: nil) == ["one", "two", "three", "four", "five", "six"])
        #expect(ranking.replacementWords(from: [], picked: nil) == [])
        #expect(ranking.replacementWords(from: [], picked: 1) == nil)
    }
}

/// Ranks the engine's parsed words against the field's local rows.
package struct SuggestionRanking {
    package static let engineLimit = 6

    let localKeys: [String]

    package init(localKeys: [String]) {
        self.localKeys = localKeys
    }

    /// Keep the cached words that still fit the query while awaiting a reply.
    package func retainedWords(for query: String, previous: [String]) -> [String] {
        let prefix = query.lowercased()
        return eligibleWords(previous.filter {
            let word = $0.lowercased()
            return word.hasPrefix(prefix) && word != prefix
        })
    }

    /// Nil preserves the displayed list when an engine row is highlighted.
    /// An empty array replaces the old engine rows with none.
    package func replacementWords(from answer: [String], picked: Int?) -> [String]? {
        if let picked, picked >= localKeys.count {
            return nil
        }
        return eligibleWords(answer)
    }

    private func eligibleWords(_ words: [String]) -> [String] {
        let local = Set(localKeys.map { $0.lowercased() })
        return Array(words.filter { !local.contains($0.lowercased()) }.prefix(Self.engineLimit))
    }
}

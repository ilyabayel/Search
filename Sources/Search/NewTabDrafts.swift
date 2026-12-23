import Foundation

/// The words left in a window's ⌘T field when it was put away without opening
/// anything: Escape, a click outside, ⌘W or ⌘T again. Each waits where it was
/// typed. Private words never come back over a regular page, where they could
/// be seen and sent for suggestions, and none come back in another space.
struct NewTabDrafts {
    struct Place: Hashable {
        let space: UUID
        let isPrivate: Bool
    }

    private var waiting: [Place: String] = [:]
    /// Regular words now up in a private field. Put away as they came, they
    /// are regular still; changed there, they are private.
    private var lent: String?

    /// The words for the field raised here, waiting no longer. A private field
    /// with none of its own takes its space's regular ones.
    mutating func take(for place: Place) -> String {
        lent = nil
        if let own = waiting.removeValue(forKey: place) {
            return own
        }
        guard place.isPrivate else {
            return ""
        }
        lent = waiting.removeValue(forKey: Place(space: place.space, isPrivate: false))
        return lent ?? ""
    }

    mutating func leave(_ words: String, at place: Place) {
        let isPrivate = place.isPrivate && words != lent
        lent = nil
        waiting[Place(space: place.space, isPrivate: isPrivate)] = words.isEmpty ? nil : words
    }
}

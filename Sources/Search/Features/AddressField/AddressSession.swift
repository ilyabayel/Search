import Foundation
import Observation

/// A window's address field: what it is up for, what is typed in it and what
/// answers it. Only its own commands change it. A view is drawn again only for
/// the parts it reads: a key typed draws the field and its list, not the window.
///
/// The window still works out the rows. It hears here when the words or the
/// site change, and hands them back with `updateRows`.
@MainActor @Observable
final class AddressSession {
    enum Change {
        case words, site
    }

    /// What the words are answered with, as the window works it out.
    struct Rows {
        var offers: [Suggestion]
        /// The rest of the best match, in grey after the words.
        var ending: String?
        /// A site to search, a Tab away.
        var siteOffer: SearchSite?
        fileprivate(set) var picked: Int?
        fileprivate(set) var pickedByTyping: Bool

        mutating func pick(_ row: Int?, byTyping: Bool = false) {
            picked = row
            pickedByTyping = byTyping
        }
    }

    /// Going down ⌘K's list, or holding ⌘ and letting go of it, tells nobody:
    /// the list draws its own walk.
    private(set) var mode: AddressMode {
        get {
            access(keyPath: \.mode)
            return currentMode
        }
        set {
            guard newValue != currentMode else {
                return
            }
            if newValue.onlyWalks(from: currentMode) {
                currentMode = newValue
            } else {
                withMutation(keyPath: \.mode) { currentMode = newValue }
            }
        }
    }
    @ObservationIgnored private var currentMode = AddressMode.closed

    /// The site Tab put in the field: what is typed next searches it.
    private(set) var site: SearchSite?
    private(set) var typed = ""
    private(set) var offers: [Suggestion] = []
    private(set) var ending: String?
    private(set) var picked: Int?
    /// The row was picked by what was typed (Arc-style tab popup), not by
    /// the arrow keys: Return takes it, and the field keeps what was typed.
    private(set) var pickedByTyping = false
    private(set) var siteOffer: SearchSite?

    @ObservationIgnored private let changed: (Change) -> Void

    init(changed: @escaping (Change) -> Void) {
        self.changed = changed
    }

    // MARK: - what the field is up for

    /// The field raised, or changed from one key to another, with its words.
    /// The mode is set first, so the rows are worked out once and are its own.
    func open(_ mode: AddressMode, typed words: String) {
        self.mode = mode
        type(words)
    }

    /// The field put away takes its site with it. What was typed is left to
    /// the caller, as an empty tab's words may be coming in its place.
    func close() {
        mode = .closed
        search(on: nil)
    }

    /// ⌘K over and its field still up, for the page now: an empty tab keeps
    /// its field, and what Return opens is worked out with it in place.
    func endTabSearch() {
        if mode.tabSearch != nil {
            mode = .pageAddress()
        }
    }

    /// The tab ⌘T's field makes goes in this group.
    func joinGroup(_ group: UUID) {
        if mode.isNewTab {
            mode = .newTab(group: group)
        }
    }

    /// ⌘K again with ⌘ still down.
    func walkTabSearch() {
        mode.walk()
    }

    /// True when there was a walk down ⌘K's list to end.
    func letGoOfCommand() -> Bool {
        mode.letGoOfCommand()
    }

    // MARK: - what is in it

    /// The same words count too: what answers them may have changed.
    func type(_ words: String) {
        typed = words
        changed(.words)
    }

    func search(on site: SearchSite?) {
        guard site != self.site else {
            return
        }
        self.site = site
        changed(.site)
    }

    /// A row walked to, which the field shows, or let go of.
    func pick(_ row: Int?) {
        updateRows { $0.pick(row) }
    }

    /// The window's rows for what is in the field. Temporary, until the session
    /// works them out itself (Phase 02, A06).
    func updateRows(_ update: (inout Rows) -> Void) {
        var rows = Rows(
            offers: offers,
            ending: ending,
            siteOffer: siteOffer,
            picked: picked,
            pickedByTyping: pickedByTyping
        )
        update(&rows)
        // Only what changed is told: each is read by views of its own.
        if offers != rows.offers {
            offers = rows.offers
        }
        if ending != rows.ending {
            ending = rows.ending
        }
        if siteOffer != rows.siteOffer {
            siteOffer = rows.siteOffer
        }
        if pickedByTyping != rows.pickedByTyping {
            pickedByTyping = rows.pickedByTyping
        }
        if picked != rows.picked {
            picked = rows.picked
        }
    }
}

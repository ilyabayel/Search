import Foundation

/// Where the address field's words go, for the window to carry out. Each case
/// says all the window needs: it asks the field nothing more.
enum AddressDecision: Equatable {
    case open(URL, Place, Origin)
    case goTo(UUID)
    /// The open tab comes into the empty half of the pair in front.
    case fillEmptyHalf(with: UUID)
    case run(AddressCommand)
    case show(InternalPage)
    /// Another app's link, for the app that opens it.
    case handOver(URL)
    /// The field goes, with nothing opened.
    case putAway
    /// Nowhere to go: the field stays and says so.
    case refuse
    case nothing

    enum Place: Equatable {
        /// A tab in front that came from no page: in this group, or in none.
        case newTab(group: UUID?)
        /// A tab out of the one in front, in its group.
        case besideTheTab(front: Bool)
        case peek
        case tabInFront
    }

    /// What the tab remembers of the address.
    enum Origin: Equatable {
        /// A row, or words searched for: nothing.
        case chosen
        /// Kept under the name it was typed by if the site sends you elsewhere.
        case typed
        /// Typed with no scheme, and nothing picked or finished from the list:
        /// the field's guess, not an address you confirmed. If it can't be
        /// found, it isn't tried again by itself unless you have been there
        /// before (DNSRetry).
        case guessed
    }
}

/// What is in the address field as a key is pressed or a row clicked, and the
/// rules for where that takes it. Deciding changes nothing.
@MainActor
struct AddressSubmission {
    /// What the field was raised for.
    enum Purpose: Equatable {
        /// ⌘L, or an empty tab's own field.
        case pageAddress
        /// ⌘T's floating field, and the group its tab will join.
        case newTab(group: UUID?)
        /// ⌘K.
        case tabSearch
    }

    enum Key {
        case plain, command, shiftCommand
    }

    var typed: String
    var rows: [Suggestion] = []
    var picked: Int?
    /// The rest of the address, in grey after what was typed.
    var ending: String?
    var site: SearchSite?
    var purpose: Purpose
    /// The tab in front holds a page, not an empty one.
    var overPage: Bool
    /// The field changes the peek in front.
    var overPeek = false
    var openTabs: Set<UUID> = []
    /// Those the empty half of a pair can take in. None without one in front.
    var tabsForEmptyHalf: Set<UUID> = []
    /// Where words go, searched for on the site if there is one.
    var destination: (String, SearchSite?) -> URL?
    /// The words as a link another app opens.
    var otherApp: (String) -> URL?

    /// Return, ⌘Return or ⇧⌘Return. A row picked from the list wins; otherwise
    /// what the field was finishing for you; otherwise what you typed.
    func decision(for key: Key) -> AddressDecision {
        if takesWordsAlone(key) {
            return wordsAlone()
        }
        if let decision = pickedRow.flatMap({ switching(to: $0, for: key) }) {
            return decision
        }
        // ⌘K proposes only pages you have open, but takes an address or words
        // too: the fields look alike, and a Return that quietly does nothing
        // is the worst answer either could give.
        if purpose == .tabSearch, typed.trimmingCharacters(in: .whitespaces).isEmpty {
            return .putAway
        }
        // The row the arrow keys chose, or else the top one: a command is
        // only ever on top, and there it is what Return does. Walked past,
        // Return goes where it always went.
        if let decision = (pickedRow ?? rows.first).flatMap({ running($0, for: key) }) {
            return decision
        }
        // vnc://, ssh://, an app's own link: typed for the app that opens
        // it, as Safari does (#1473), not searched for.
        if picked == nil, ending == nil, site == nil, let link = otherApp(typed) {
            return .handOver(link)
        }
        guard let url = target else {
            return .refuse
        }
        return going(to: url, place(for: key), origin)
    }

    /// A row clicked in the list goes where Return on it would. The row the
    /// arrow keys walked to, the ending and the words have no say.
    func decision(forClicked row: Suggestion) -> AddressDecision {
        switching(to: row, for: .plain)
            ?? running(row, for: .plain)
            ?? going(to: row.url, place(for: .plain), .chosen)
    }

    /// ⇧Return: exactly what was typed, searched for with an engine of its own
    /// where Return would go. The row picked, the ending, a site in the field
    /// and a site shortcut are all passed over.
    func decision(searchingWith engine: (String) -> URL?) -> AddressDecision {
        engine(typed).map { going(to: $0, place(for: .plain), .chosen) } ?? .refuse
    }

    /// An explicit address skips draft completion, commands and site searches,
    /// but goes where Return would send an address from this field.
    func decision(toOpen address: URL) -> AddressDecision {
        .open(address, place(for: .plain), .typed)
    }

    /// A page already open is switched to, not opened again.
    private func switching(to row: Suggestion, for key: Key) -> AddressDecision? {
        guard let id = row.tab, openTabs.contains(id) else {
            return nil
        }
        return key == .plain && tabsForEmptyHalf.contains(id) ? .fillEmptyHalf(with: id) : .goTo(id)
    }

    private func running(_ row: Suggestion, for key: Key) -> AddressDecision? {
        guard case .command(let command) = row.kind else {
            return nil
        }
        return command == .openBlankTab && key != .plain ? .nothing : .run(command)
    }

    /// ⌘Return in ⌘T's floating field: exactly what is in the field, in a tab
    /// of its own as Return would, no row of the list and no grey ending taken
    /// (#2308). An ending accepted with Tab is in the field. The same with a
    /// site there, but not for ⇧⌘Return.
    private func takesWordsAlone(_ key: Key) -> Bool {
        guard case .newTab = purpose else {
            return false
        }
        return key == .command || key == .shiftCommand && site == nil
    }

    private func wordsAlone() -> AddressDecision {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = destination(text, site) else {
            return .refuse
        }
        // After a site, an address too is only words to search it for.
        let isAddress = site == nil && Address.url(from: text) != nil
        return going(to: url, place(for: .plain), isAddress ? typedOrigin : .chosen)
    }

    /// search://settings and the rest: the page's own tab, one of each.
    private func going(
        to url: URL,
        _ place: AddressDecision.Place,
        _ origin: AddressDecision.Origin
    ) -> AddressDecision {
        InternalPage(url: url).map { .show($0) } ?? .open(url, place, origin)
    }

    private var pickedRow: Suggestion? {
        picked.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
    }

    private var target: URL? {
        if let pickedRow {
            return pickedRow.url
        }
        if let ending {
            let completed = typed + ending
            return History.finishedPlace(completed, among: rows) ?? Address.url(from: completed)
        }
        return destination(typed, site)
    }

    private var origin: AddressDecision.Origin {
        if picked != nil {
            return .chosen
        }
        if ending != nil {
            return .typed
        }
        guard Address.url(from: typed) != nil else {
            return .chosen
        }
        return site == nil ? typedOrigin : .typed
    }

    private var typedOrigin: AddressDecision.Origin {
        typed.contains("://") ? .typed : .guessed
    }

    private func place(for key: Key) -> AddressDecision.Place {
        if key != .plain {
            return .besideTheTab(front: key == .shiftCommand)
        }
        if case .newTab(let group) = purpose {
            return .newTab(group: group)
        }
        // Words given to ⌘K over a page leave that page as it was.
        if purpose == .tabSearch, overPage {
            return .newTab(group: nil)
        }
        return overPeek ? .peek : .tabInFront
    }
}

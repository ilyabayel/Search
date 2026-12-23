import Foundation

/// What a window's address field is up for. One at a time: each mode holds only
/// the facts that mean something in it, and they go when it does.
///
/// An empty tab shows its field while this is closed. Only the window knows the
/// tab in front, so it works that out (`Browser.fieldShowing`).
enum AddressMode: Equatable {
    case closed
    case pageAddress(PageAddress = PageAddress())
    /// ⌘T's floating field, and the group its tab will join.
    case newTab(group: UUID? = nil)
    case tabSearch(TabSearch = TabSearch())

    /// ⌘L.
    struct PageAddress: Equatable {
        /// In the address bar rather than floating over the page.
        var inAddressLine = false
        /// For the peek in front, not the tab under it.
        var editsPeek = false
    }

    /// ⌘K. Letting go of ⌘ takes the row picked only after a walk, so the two
    /// are kept apart.
    struct TabSearch: Equatable {
        /// ⌘ has been down since the field was raised.
        var commandHeld = false
        /// The list was stepped down with ⌘K.
        var walked = false
    }

    var isOpen: Bool {
        self != .closed
    }

    var isNewTab: Bool {
        if case .newTab = self {
            return true
        }
        return false
    }

    var newTabGroup: UUID? {
        if case .newTab(let group) = self {
            return group
        }
        return nil
    }

    var pageAddress: PageAddress? {
        if case .pageAddress(let facts) = self {
            return facts
        }
        return nil
    }

    var tabSearch: TabSearch? {
        if case .tabSearch(let facts) = self {
            return facts
        }
        return nil
    }

    /// ⌘K again with ⌘ still down.
    mutating func walk() {
        if var facts = tabSearch {
            facts.walked = true
            self = .tabSearch(facts)
        }
    }

    /// The walk is over, and ⌘K pressed next is a fresh press. True when there
    /// was one.
    mutating func letGoOfCommand() -> Bool {
        guard let facts = tabSearch else {
            return false
        }
        self = .tabSearch()
        return facts.walked
    }

    /// Going from `other` to this, ⌘K stays up: at most how its list is
    /// walked changes, which the window doesn't show.
    func onlyWalks(from other: AddressMode) -> Bool {
        tabSearch != nil && other.tabSearch != nil
    }
}

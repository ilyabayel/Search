import Observation

/// What a window's address field is up for, what is typed in it and what
/// answers it (`Browser.typing`). A view is drawn again only for the parts it
/// reads: a key typed draws the field and its list, not the window.
///
/// Browser owns one per window and changes it with its own commands.
@MainActor @Observable
final class FieldState {
    /// What the field is up for. Going down ⌘K's list, or holding ⌘ and letting
    /// go of it, tells nobody: the list draws its own walk.
    var mode: AddressMode {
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
    var site: SearchSite?
    var typed = ""
    var offers: [Suggestion] = []
    var ending: String?
    var picked: Int?
    /// The row was picked by what was typed (Arc-style tab popup), not by
    /// the arrow keys: Return takes it, and the field keeps what was typed.
    var pickedByTyping = false
    var siteOffer: SearchSite?
}

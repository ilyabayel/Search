import AppKit

/// The system sound, except on a test run (SEARCH_PROBE), which beeps at
/// nobody. Search's own is Feedback.beep, out of this package's reach.
func developerBeep() {
    guard getenv("SEARCH_PROBE") == nil else {
        return
    }
    NSSound.beep()
}

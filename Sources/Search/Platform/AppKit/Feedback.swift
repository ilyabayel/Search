import AppKit

/// The trackpad taps and system sounds Search makes. A test run makes none:
/// several run at once beside somebody at work, who would feel their taps and
/// hear their beeps.
enum Feedback {
    /// A test run: a probe (Store.testing), or the unit tests' own process.
    static var quiet: Bool {
        Store.testing || NSClassFromString("XCTestCase") != nil
    }

    static func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard !quiet else {
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    static func beep() {
        guard !quiet else {
            return
        }
        NSSound.beep()
    }

    /// AppKit beeps by itself for a key nothing took, as the keys a test
    /// presses often are. For a test run that sound is taken off every
    /// responder; anywhere else this does nothing.
    static func silenceTestRun() {
        _ = silenced
    }

    private static let silenced: Void = {
        guard quiet,
              let method = class_getInstanceMethod(NSResponder.self, #selector(NSResponder.noResponder(for:)))
        else {
            return
        }
        let nothing: @convention(block) (NSResponder, Selector) -> Void = { _, _ in }
        method_setImplementation(method, imp_implementationWithBlock(nothing))
    }()
}

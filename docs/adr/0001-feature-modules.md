# Introduce feature modules incrementally

Changes to individual features often span the window, tab and settings code, making local changes difficult to verify. Give each feature explicit ownership of its state and pass in the dependencies it needs using native Swift. Establish these interfaces within Search first, then use SwiftPM targets to enforce dependency direction for independent modules.

## Consequences

We accept weaker compiler enforcement during migration so that each change can ship and be reverted independently. Features may use view models or pure transformations as appropriate. Adding a third-party architecture dependency requires a concrete need.

Each step must keep Search working on macOS 14 and later, preserve user-visible behavior, session and data compatibility, privacy and profile isolation, and avoid significant performance regressions. Cover the behavior being moved with tests.

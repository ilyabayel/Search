# Assign state to the lifetime it follows

Windows can share tabs, switch between profiles in a merged window and release pages while tabs sleep. Each module owns its state and exposes operations to change it. A single application store would couple these independent lifetimes and make individual features harder to test.

## Ownership

| Lifetime | Responsibility |
| --- | --- |
| Application | Shared preferences, window registry and global resources |
| Profile | Default history, bookmarks, downloads and spaces |
| Window | Focus, panels, address field and active space |
| Space | Name, appearance, website sign-in policy and separate history when using its own store |
| Window and space together | Tab order, selection, groups and splits |
| Tab | Identity, metadata, address and restoration state |
| Page | Live web view, navigation, message handlers and observers |

The window coordinator assembles features, manages window lifetime, routes commands and coordinates operations across modules. The current Browser can take this role incrementally. Rename it once its responsibilities match.

Each window keeps its profile even when the host window changes in full screen. With shared tabs enabled, coordinate changes across rows while preserving each window's own view. A tab may have no live page. Ending a page session must release its resources while preserving the tab and any resources shared with other pages.

## Dependencies

Create shared instances at composition points. Pass new modules only the values and operations they need. Keep domain rules independent of UI and WebKit wherever possible.

Use direct calls for commands and queries, async/await for asynchronous work, Observation for new observable UI state and typed events for independent subscribers. Avoid a global event bus. Cross-window operations must explicitly coordinate the affected owners.

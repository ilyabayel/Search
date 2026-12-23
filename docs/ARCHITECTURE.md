# Search architecture

## Current layout

[Package.swift](../Package.swift) builds Search as a macOS executable. The application and both downloadable developer tools libraries depend on SearchPluginAPI. The application also depends on SearchSuggestions, a Swift 6 library with no dependencies of its own. DevToolsLite and DevToolsFull share sources through links to DevToolsShared. Keep this packaging independent of the application refactor.

| Area | Start here | What to trace |
| --- | --- | --- |
| Windows and profiles | Windows.swift, OneWindow.swift, Profiles.swift | Window lifetime, profile identity and hosting |
| Tabs and spaces | Browser.swift, Spaces.swift, Twins.swift | Order, selection and changes across windows |
| Page lifetime | Tab.swift, SidePanel.swift | Web view creation, script ownership and cleanup |
| Address field | [SearchSuggestions](../Sources/SearchSuggestions/) (SuggestionSession.swift, QueryPolicy.swift, SuggestionRanking.swift), Browser.swift, EngineSuggest.swift, Omnibox.swift | Query eligibility, transport and result selection |
| Settings | Prefs.swift, SettingsIndex.swift, Settings.swift | Persistence, availability and controls |
| Restoration | Browser.swift, Windows.swift, Session.swift | Ownership of saved rows and window records |

Unless linked elsewhere, these files live in [Sources/Search](../Sources/Search/). See the [glossary](../GLOSSARY.md) and [ownership decisions](adr/0002-state-ownership.md) for the intended responsibilities.

QueryPolicy owns suggestion eligibility. Browser supplies the field context and
the address, shortcut and engine facts to a window-scoped SuggestionSession.
EngineSuggest owns the endpoint catalog, custom endpoint configuration and
profile-aware transport. QueryPolicyTests exercise eligibility without a window
or TestWorld.

These three types and their values form the SearchSuggestions target, with
`package` access for Search. Search passes in the operations the target needs:
Engine's template expansion and host rules and EngineSuggester's transport.
The network adapter, endpoint catalog and row conversion stay in Search.
SearchSuggestionsTests uses Swift Testing and does not load Search. A change
to an eligibility, ranking or session rule needs only this target and its
tests. Browser changes only when a rule needs a new fact about the window.

SuggestionRanking owns cached prefix matching, local-key deduplication,
the engine row limit and the decision to retain a highlighted engine row.
Browser supplies the current local keys and selection and converts the
returned words into rows with the current search destination. AddressSession
owns the displayed rows and selection in both field presentations.
SuggestionSession owns the last compatible answer, debounce, timeout, request
identity and diagnostics. Browser updates the session when the field or its
site changes and ends it when the field or window closes, or when the tab,
space, shortcuts or engine settings change under it. The session drops cached answers
from another context by itself. Browser hands out a read-only copy of the
counters, which Bench reports on test runs. The session
checks the current field at dispatch and delivery and uses its latest local
keys and selection. SuggestionSessionTests exercise these transitions with
controlled time and a transport that can reply after cancellation.

[NewTabDrafts](../Sources/Search/Features/AddressField/NewTabDrafts.swift) keeps the [new tab
draft](../GLOSSARY.md) of each space in a window, private words apart from regular ones, and
decides which words a raised field may show. AddressSession owns one per window. Browser names
the place, the space and whether the field is private, as it raises the field with
`openNewTab`, takes the words for a private tab with `takeNewTabDraft`, or leaves them there
with `leaveNewTabDraft`, before the field closes or the space changes. Browser also clears the
field when a private tab leaves a window that has no other tab. A switch of space leaves ⌘T's
words in NewTabDrafts. An empty tab's own words are its [tab draft](../GLOSSARY.md): Browser's
`keepDraft` stores them before another tab comes in front, as the session's `draftForEmptyTab`
gives them. Words that picked a tab or ran a command are used up, and no draft is kept of them
(`spendingWords`). With New tabs are private, ⌘T types the words into the session of the window
that holds the new tab. That is the one way words reach another window's field, apart from an
empty tab moved there with its own.

[AddressSubmission](../Sources/Search/Features/AddressField/AddressSubmission.swift)
decides where Return, ⌘Return, ⇧⌘Return, ⇧Return, Paste and Go and a clicked row lead. It is
a value: Browser fills it with what is in the field and facts about the tabs, and gets back
an AddressDecision that names the tab, its group and whether the address was typed or
guessed. Deciding changes nothing. Browser's `carryOut` opens, selects or runs what was
decided and leaves the field as that operation needs. AddressDecisionTests exercise the
rules without a window. `destination(for:site:)` takes the site in the field from its caller.

[AddressMode](../Sources/Search/Features/AddressField/AddressMode.swift) says what the address
field is up for: closed, the page's address, a new tab or tab search, each with only its own
facts. AddressSession changes it with `open`, `openNewTab` for ⌘T, `close`, `endTabSearch`,
which leaves the field up for the page, `joinGroup`, a step down ⌘K's list and letting go of ⌘.
Everything that raises or closes the field uses these, most through Browser's `openField`,
`closeField` and `endTabSearch`. `editing`, `launching`, `summoning` and the other old flags
are read from it and can't be set. An empty tab, in a split too, shows its own field while the
mode is closed: Browser works that out in `fieldShowing`.

[AddressSession](../Sources/Search/Features/AddressField/AddressSession.swift) owns the mode,
the site, the words, the rows and the selection of a window's field, one per window. They
change only through its commands and, until A06, `updateRows`. It knows nothing of Browser. It tells the window through one
callback when the words or the site change, once for a mode opened with its words. Until A06
the window then works out the rows and hands them back with `updateRows`. Browser's `typed`,
`siteChip`, `picked`, `offers`, `ending` and `siteOffer` forward to the session until A07.
AddressSessionTests exercise it without a window.

The session uses Observation, so a view is drawn again only for the properties it reads,
through Browser or directly, and Browser's `objectWillChange` says nothing of them. A view
that also reads which tab is in front must observe Browser, as HomeGrid, HomeTiles and
IPhoneAskNewTab do. AddressRefreshTests hold both rules.

[Feedback](../Sources/Search/Platform/AppKit/Feedback.swift) makes Search's trackpad
taps and system sounds, and makes none on a test run, where it also stops AppKit's
beep for a key nothing took. New taps and beeps go through it. DevToolsFull, a
separate package, has its own `developerBeep`.

## Migration

Use the [specification](refactoring/SPEC.md), [roadmap](refactoring/ROADMAP.md), [baseline](refactoring/BASELINE.md) and [completion checklist](refactoring/DEFINITION-OF-DONE.md) to plan and review each extraction.

Follow [ADR 0001](adr/0001-feature-modules.md). Move code with the feature being changed. The following directories describe the intended layout inside Search.

| Directory | Contents |
| --- | --- |
| Application | Launch and assembly of shared dependencies |
| Windows | Window composition, command routing and coordination |
| Features/&lt;Feature&gt; | A feature's rules, state, views and dedicated adapters |
| Platform/AppKit and Platform/WebKit | Framework integration reused across features |
| SharedUI | Reusable visual elements |

Keep shared concepts with a named owner. Avoid a catch-all SearchCore target and generic utility folders.

### Target responsibilities

These names describe planned responsibilities. A pure function may be enough for a rule. Introduce a separate type when it clarifies ownership or hides decisions from callers.

| Owner | What belongs there |
| --- | --- |
| WindowCoordinator | Window state, lifetime, assembly, command routing, carrying out address decisions and coordination between features |
| AddressSession | Field state, input interpretation, completion, selection and the decision an address command leads to. The window carries it out. |
| SuggestionSession | Query eligibility, local and remote results, cancellation, ranking and deduplication. Reuse EngineSuggester for transport. |
| TabCollection | The row's sole mutable collection. Insert, select, move, group and close through commands. Keep ordering, selection and split layout consistent. |
| SpaceSession | Switching the window's active space and parking its rows |
| Tab | Identity, metadata, restoration and lifecycle, with an optional PageSession |
| PageSession | One live web view, its navigation, scripts, observers and media state |
| TabWindowBinding | Delegates, subscriptions and commands for the tab's current window. See [ADR 0003](adr/0003-tab-window-binding.md). |
| SidePanel and PermissionCoordinator | Panel presentation and permission requests, each with its own lifetime |
| SessionPersistence | Snapshot encoding, restoration and coordination with Disk |

### Extraction order

Start with test infrastructure and dependency checks. Then proceed in this order, reviewing the remaining sequence after each major extraction.

1. Extract SuggestionSession. Keep the existing field state and verify privacy, cancellation and ranking. Done in [Phase 01](refactoring/phases/01-suggestions.md#s05-audit-evidence).
2. Move input handling and decisions into AddressSession. The window carries the decisions out.
3. Consolidate settings availability and live reload rules.
4. Pair WebKit script registration with cleanup in ScriptRegistry.
5. Extract PageSession and verify sleep, wake and shared controller cleanup.
6. Isolate TabWindowBinding and verify repeated moves between windows.
7. Compute tab order and selection from identifiers. Check unique IDs, valid selection, pin order, group and split integrity, and agreement between visible and keyboard order.
8. Move sole ownership of row mutations into TabCollection.
9. Extract SessionPersistence while preserving saved formats and shutdown guarantees.
10. Review remaining Browser extensions. Move feature rules to their owners, value calculations to value types and framework delegates to adapters where useful.
11. Rename Browser to WindowCoordinator once only window coordination remains.

During each extraction, redirect the old entry point to the new owner, migrate callers and remove the temporary forwarding method. Keep a single source of mutable state throughout. Keep window commands on the coordinator and place new standalone features outside Browser extensions.

## Dependency direction

The application assembles features and platform adapters. Features consume domain rules and explicit operations. Adapters implement those operations. Rules depend only on the values they need. Keep the graph acyclic and declare target dependencies in Package.swift. Libraries must never import the Search executable. Use the narrowest access level that works, including `package` for interfaces shared only within this package.

Extract a sibling SwiftPM target when a feature has independent responsibilities, a small interface and isolated tests. SearchSuggestions is the first extraction. SearchTabs, SearchSessions, SearchPreferences, SearchWebKit and SearchDesign remain candidates. Add a guide under `docs/modules/` when a complex module needs its invariants and testing approach explained.

Register each domain-only target in `DOMAIN_TARGETS` in [check-dependency-boundaries](../scripts/check-dependency-boundaries) when it is introduced. The checker rejects cycles, library dependencies on Search and imports of Search, SwiftUI, AppKit or WebKit in domain targets. It examines imports in every conditional compilation branch. SearchSuggestions is registered, and a fixture test confirms that the checker examines it in this package. Test targets and the platform-aware application and developer tools retain their framework access.

## Safe extraction

1. Capture observable behavior before moving it. Give privacy and data integrity their own regression cases.
2. Define the feature interface and move the implementation behind it.
3. Compare results with the original behavior, including failure and cancellation paths.
4. Remove the old implementation. Retire implementation-specific tests only after equivalent behavior is covered.

### Tests

Use Swift Testing for new isolated modules. Keep existing XCTest suites. Test rules and state transitions with local fixtures, controllable clocks and transports, and separate temporary directories for persistence. Most tests should run without Browser, NSWindow or WKWebView.

Exercise real framework and storage behavior in integration tests. Keep TestWorld for existing tests that need process-wide setup. Enable parallel execution only for tests with independent state. Cover focus, keyboard and window interactions in UI tests and reserve end-to-end tests for critical browsing paths.

### Concurrency and resources

Follow [ADR 0004](adr/0004-resource-budgets.md) for timers, background work and resource budgets, and [ADR 0005](adr/0005-fast-feedback.md) for build and test times.

Use Swift 6 language mode in new independent targets. Migrate existing Swift 5 targets individually. Keep UI and web view access on MainActor. Use value types for pure rules, Sendable values across isolation domains and actors for shared mutable state that needs isolation. Choose the execution context for expensive work explicitly. Prefer structured concurrency. Document the reason for detached tasks, unchecked Sendable conformances or unsafe isolation exceptions. Retain working dispatch queues where migration has no concrete benefit.

The owner cancels outstanding operations when their lifetime ends. Check that results still belong to the current request or page before applying them, including when the same query is repeated. Keep registration and cleanup together. Own subscriptions explicitly, make repeated stops safe and use deinitialization as a fallback. Test sleep, wake, close and recreation with shared WebKit resources.

### Persistence

Capture a consistent immutable snapshot before background work. The persistence adapter owns encoding and compatibility. Disk owns write ordering, replacement, backups and coordination with deletion. Preserve synchronous saves at shutdown and test delayed writes racing with deletion and quit. Keep the on-disk format stable through extraction.

## Verification

The hosted Swift Format workflow checks formatting. No hosted job runs strict SwiftLint, so run it locally. Search Verification checks dependency boundaries, builds SearchSuggestions alone, builds the executable, and runs the module's tests and the focused integration suites listed in `scripts/verify-search`. See [verification](refactoring/VERIFICATION.md) for local reproduction, evidence and required checks. Add each extracted module's tests to the same script. Require the full integration suite once stable. Track existing violations and reject increases.

Review new files over 400 lines, types over 250 lines, functions over 50 lines and cyclomatic complexity above 10. The independent `complexity-report` job publishes these findings with their measurements and comparison to the base revision. See [advisory complexity reporting](refactoring/VERIFICATION.md#advisory-complexity-report-f03). The existing [SwiftLint configuration](../.swiftlint.yml) runs in strict mode and keeps its own blocking thresholds.

# Phase 01 · Search suggestions

## Problem Statement

While a person types, changes tabs or chooses a site, an earlier network request can still be in flight. The window currently decides which text may leave the Mac, when to clear prior results and how to apply replies. Testing a single eligibility rule often requires constructing a window model. A regression could expose private input or change the row selected just before Return.

## Solution

Give each window one suggestion session. Keep the inline and floating address fields responsive with local results, request eligible completions from the chosen engine and apply an answer only while it still belongs to the current interaction.

## User Stories

1. As a new user, I want engine suggestions off by default, so that typing alone sends nothing to a provider.
2. As a search user, I want eligible words sent to my configured engine, so that the results reflect my choice.
3. As a private tab user, I want no suggestion requests, so that my typing stays local.
4. As a user pasting sensitive text, I want addresses, paths, email and secret-like strings excluded, so that they never become suggestion requests.
5. As a keyboard user, I want the tab switcher to stay local, so that finding an open page sends no query.
6. As a shortcut user, I want shortcut text kept from the default engine, so that it reaches only the site I chose.
7. As a site search user, I want engine suggestions only when the selected site matches the engine, so that unrelated providers learn nothing.
8. As a custom engine user, I want suggestions withheld when no valid endpoint exists, so that the app respects my configuration.
9. As a profile user, I want requests to use my profile's network settings, so that proxy behavior remains consistent.
10. As a space user, I want local history from the active space, so that switching spaces cannot reveal visits from another store.
11. As a fast typist, I want rapid edits combined into one request after a pause, so that intermediate text stays local.
12. As a search user, I want relevant prior results to remain while I type, so that the list stays readable.
13. As a search user, I want local results first and duplicates removed, so that useful rows remain easy to find.
14. As a keyboard user, I want a highlighted suggestion to stay put, so that Return still opens my choice.
15. As a user changing engines, I want obsolete replies discarded even for identical text, so that only the current engine contributes.
16. As a user dismissing the field, I want late replies ignored, so that the list stays closed.
17. As a multi-window user, I want independent requests in each window, so that typing in one leaves the other untouched.
18. As a user on a slow connection, I want local results available after timeout, so that search remains usable.
19. As a privacy-conscious user, I want redirects refused, so that my words cannot be forwarded to another host.
20. As a user switching field presentations, I want the same suggestions inline and floating, so that I can use either layout.
21. As a tester, I want request counters retained, so that I can check cancellation and timeouts without recording query text.
22. As a maintainer, I want to verify eligibility without a window, so that a rule change stays local.

## Implementation Decisions

The window supplies a query context and local candidates. The session decides whether to request suggestions, keeps eligible prior results while waiting and returns results for the current query. FieldState remains the sole owner of visible rows and selection. The window still owns focus, opening URLs and tab switching. Keep existing history lookup in Search and use the active space's history. Defer full address command extraction to phase 02.

| Event | Contract |
| --- | --- |
| Text or context changes | Supply current text, mode, privacy, profile, space, engine, site and shortcut facts. Invalidate superseded work even when text is unchanged. |
| Request becomes eligible | Use the existing transport with a 120 ms pause and 0.8 second timeout. Retain profile routing and ephemeral network configuration. |
| Selection changes | Read the latest selection when applying results. Preserve any engine row the user has highlighted. |
| Reply arrives | Recheck request identity, visibility and eligibility. Merge against current local keys. Never apply a response to a different interaction. |
| Field ends or window retires | Cancel work and clear session results. Repeated termination is safe. A reopened field starts a fresh interaction. |

Keep QueryPolicy and result merging independent of application types. Reuse EngineSuggester for transport. The application supplies a narrow adapter for profile routing, existing engine configuration and diagnostics. The new Swift 6 library must build without importing Search or UI frameworks.

## Testing Decisions

Drive the session through updates and termination. Observe requested destinations, returned rows and selection rather than private cache contents. Use a controllable clock and transport capable of delivering a cancelled reply. Exercise A → B → A, including identical text in different contexts. No test should depend on a public provider or a real user's input.

Keep EngineSuggestTests for eligibility and parsing, SuggestionRowWordsTests for row presentation and OmniboxTransitionTests for field behavior. Add isolated Swift Testing cases for the extracted contract. Use existing window interactions for adapter wiring and the test-only diagnostics for counters.

| Case | Expected evidence |
| --- | --- |
| Disabled setting, private tab, empty input, tab switcher, shortcut or unrelated site chip | Zero transport calls |
| Address, file path, email or secret-like input | Zero transport calls |
| Ordinary query and a site chip matching the chosen engine | Correct destination and profile, with no real external request |
| Rapid edits, dismissal, identical text after changing engine or space | Only the active context can update the list |
| Pending request | Prior matching prefixes remain, excluding exact and duplicate local keys |
| Completed request | Local rows stay first. At most six engine rows. Preserve a highlighted engine row. |
| Timeout, cancellation, malformed response or redirect | Local results remain usable. No redirect is followed. |

## Out of Scope

Changing providers, enabling suggestions by default, changing ranking or network policy, redesigning the field, moving all history storage or extracting the full address command system. Track any existing behavioral defect separately from the extraction.

## Further Notes

**Status** — S01–S05 are complete locally. Hosted checks are pending. Started after the [foundations review](00-foundations.md). One task per reversible PR. Follow the [specification](../SPEC.md) and [completion checklist](../DEFINITION-OF-DONE.md).

### S01 · Capture current behavior

**Depends on** — F00–F03.

**Change** — Extend EngineSuggestTests and relevant window integration tests. Capture the matrix below for both inline and floating fields where applicable. Use synthetic text and controlled local replies. Keep the existing test-only endpoint restriction. Restore preferences and test state after each case.

**Verify and accept** — Run the [focused suites](00-foundations.md#f01--build-and-test-the-application-in-ci) and record which cases are covered. If an expected invariant already fails, document the reproduction and handle the behavior fix separately. Do not encode a privacy defect as a passing expectation. Move deterministic race cases requiring a fake transport into S03.

**Rollback** — Revert test changes and any test-only fixtures. Confirm no production endpoint was modified.

#### S01 characterization evidence

Starting revision `51bbdd3cc2fa26a8afc1406e2fcf5c6277598c8e`. The Phase 00
handoff is recorded in [verification](../VERIFICATION.md) and the [baseline](../BASELINE.md),
including the passing focused run, existing full-suite failures, toolchain and
measurement protocol. Hosted check configuration remains a Phase 00 follow-up.

`EngineSuggestFieldTests.swift` extends the required `EngineSuggestTests` suite.
The cases drive the window's existing field commands in inline and floating
address mode, and observe rows, selection, navigation and requests recorded by
the existing loopback-only `LocalPageServer`. Each presentation uses a disposable
profile, restores changed preferences and cleans up its profile and tabs. The
proxy case uses a reserved `.invalid` destination and a local rejecting proxy.
All other requests in the new cases use loopback endpoints.

| Behavior | Characterization |
| --- | --- |
| Disabled, empty, sensitive input, keyword, unrelated site, tab switcher, private tab | `testFieldDoesNotSendIneligibleText` checks zero requests and zero engine rows after the debounce interval. Existing policy tests cover additional address and secret shapes. |
| Ordinary search, prefix reuse, case-insensitive duplicates and six engine rows | `testFieldMergesLocalAndEngineRowsAndKeepsThePickedRow` checks row order, excludes an exact match, keeps the matching prefix while the reply is held, selects it with arrow keys and submits to a local URL. |
| Matching site, local history ordering and duplicate removal | `testFieldKeepsSiteHistoryFirstAndDeduplicatesEngineRows` checks the search row, past search and engine rows in order, including a case-insensitive duplicate of the past search in both completed and pending replies. |
| Separate sign-ins and history | `testFieldUsesHistoryFromTheActiveSpace` seeds different searches in each space and checks the rows on either side of a switch. |
| Custom endpoints | `testFieldUsesCustomEndpointOnlyWhenConfigured` exercises missing, invalid and valid loopback endpoints without the general test override. |
| Profile routing and session privacy | `testFieldRequestsFollowTheProfilesNetworkRoute` checks the session configuration and observes a CONNECT at a local proxy selected for the window's profile. With shared extensions, both profiles use Personal's route. |
| Timeout, malformed response and redirect | `testFieldKeepsLocalRowsAfterMalformedTimeoutAndRedirectReplies` retains the local rows, observes the timeout counter and checks that the redirect target is never requested. |
| Dismissal | `testDismissingTheFieldWhileAReplyIsPendingKeepsItClosed` waits until a request starts, dismisses the field and releases the local reply. |

Carry the remaining controlled races into ticket 08 (S03). A transport that can
deliver a cancelled reply and a controlled clock are needed for A → B → A,
identical text following a context switch, dismissal followed by reopening with
the same text, retirement, independent windows, exact debounce and timeout
boundaries and selection changes immediately before reply delivery. Include
different extension proxy owners and capture the profile and destination of
each request. The S01 request tests exercise the current configured proxy route.

Local verification on 2026-12-21 UTC, using the baseline Mac/Xcode/Swift toolchain:
`rtk proxy scripts/verify-search` built Search in 25.40 s and built the tests in
13.93 s with existing compiler warnings. The three focused runs passed all
30 discovered tests (23, 5 and 2) in 16.502 s, 0.043 s and 8.202 s respectively.
The increased test time includes the new local HTTP waits. Application sources,
target dependencies and performance-critical paths have no changes in S01.
After review, the same command passed all 30 cases again in 16.552 s,
0.022 s and 8.153 s respectively. The cached application build took 0.23 s
and the incremental test build 5.46 s. SwiftLint, SwiftFormat and the dependency
boundary checker (seven targets) passed.

The complete integration run on 2026-12-22 UTC (`rtk proxy swift test --skip-build`)
executed 3,277 SearchTests with 26 skips and 40 failures (3 unexpected) in
31 cases in 1,524.235 s. All four DevToolsFullUnitTests passed. All 23
EngineSuggestTests and five SuggestionRowWordsTests passed in the full process.
The known `OmniboxTransitionTests/testBlankFieldUsesTheWindowCenterWhenRequested`
failure recurred, while the companion transition test passed. Thirty failing
cases match the F00 inventory. `FoldIconsEdgeTests/testTheTitlesOpenWithoutMovingWhatIsOnScreen`
was already recorded in F01, and F00's `IncreasedContrastTests/testFollowsTheSettingLive`
passed this time. The failure inventory contains no newly observed failing
case relative to F00 and F01. No suggestion privacy invariant failed.

### S02 · Extract query eligibility

**Depends on** — S01.

**Change** — Within the address bar feature, introduce a value-based QueryPolicy. Supply the text, preference, private and switcher flags, shortcut match, site host and engine configuration. Derive these facts in the application using existing Engine, Keyword and SearchSite behavior. Make one decision for both dispatch and response validation. Keep Browser.engineQuestion temporarily as a forwarding entry point. Avoid introducing a second list of engines.

**Verify and accept** — Exercise the eligibility cases in the acceptance matrix without Browser, TestWorld or a web view. Preserve the custom endpoint rules and existing EngineSuggest.sendable filtering. Check Settings still reports the same engine availability. A new eligibility case requires only rule and test changes.

**Rollback** — Revert the extraction and restore the original call path. Retain S01 coverage.

#### S02 extraction evidence

Starting revision `a46c733c6fe13e468bae1ec25ab5ab11ba51098b`.
QueryPolicy owns the decision and the text filter. Browser.engineQuestion
supplies field values, using Address, Keyword, SearchSite and Engine to
derive the corresponding facts. Both dispatch and reply validation use this
entry point. Address recognition, shortcut matching and endpoint resolution
remain short-circuited for ineligible input. EngineSuggest supplies the
configured endpoint, including the test-only override, and Settings still
uses its existing endpoint catalog.
There are no new targets, dependencies, mutable state or persisted values.
Reverting the extraction requires no data migration.

QueryPolicyTests exercises the eligibility matrix with synthetic context
values and no Browser, TestWorld or WebKit. The existing EngineSuggestTests
still exercise the real address recognizer, engine configuration, shortcut
and site wiring, local transport and both field presentations.

To verify that changing a rule is local, a temporary Swift 6 package
containing only QueryPolicy, Engine and QueryPolicyTests was built on the
macOS 14 deployment target. Changing the length-boundary test to expect a
79-character limit caused it to fail against the original policy. Changing
the limit in QueryPolicy made all seven tests pass. The temporary package was
removed and the production limit remains 80.

Local verification on 2026-12-22 UTC used Xcode 27.2 (27B52), Swift 6.4.2
and arm64. The incremental Search build took 25.93 s and the test build
29.45 s. The final `rtk proxy scripts/verify-search` run passed all 37
discovered tests. QueryPolicyTests took 0.002 s for seven tests.
EngineSuggestTests, SuggestionRowWordsTests and OmniboxTransitionTests
took 16.636 s, 0.023 s and 8.226 s, respectively, comparable to S01.
SwiftLint, SwiftFormat and dependency boundaries also passed. The policy
and Engine typechecked separately in Swift 6 against macOS 14.
The hidden-application performance measurements remain for the S05 audit.

The complete integration test inventory was exercised on the same revision
in three serial processes. The first `swift test --skip-build` was
interrupted after several minutes without progress. Continuing with completed suites
excluded stalled in ReaderGuessTests, which passed in the next fresh
process. The final discovery list and the combined case results matched
exactly: 3,284 SearchTests with 3,199 passing, 26 skipped and 59 failing
cases, plus all four passing DevToolsFullUnitTests. All four suggestion
suites also passed in this run.

Of the 59 failing cases, 21 were recorded during S01 or Phase 00. Each of
the other 38 was rerun in a fresh process for its suite, and 37 passed.
`DownloadsOpeningTests/testTheWindowResizesInSmallSteps` failed again.
A clean build of the starting revision in a detached worktree reproduced
the same three assertions (no resize notifications and the original
panel height). The complete suite therefore remains unsuitable as a
passing gate, with no newly reproducible failure attributed to S02.

### S03 · Give each window a suggestion session

**Depends on** — S02.

**Change** — Introduce SuggestionSession with update and end operations. Inject a narrow request and cancellation interface around EngineSuggester. Pass values for local keys and the current selection. Keep a request identity independent of text. Invalidate outstanding work on dismissal or context changes. Ensure the response still belongs to the active field, profile, space, privacy mode, site and engine. Clear cached answers when their context becomes invalid.

**Verify and accept** — Use a fake that can deliver after cancellation. Issue A, B, A with identical first and last text. Deliver replies out of order and after dismissal. Change selection while waiting. Run two windows independently. Prove updates occur only in the intended window and repeated end calls are safe. Preserve the existing 120 ms debounce, 0.8 second timeout, prefix reuse and case-insensitive deduplication. Keep Bench counters for asked, cancelled and tooSlow.

**Rollback** — Revert session wiring and its owner together. Keep the extracted policy. Never run old and new transports concurrently.

#### S03 ticket 07 · Result ranking

Starting revision `1fa04aed6a46a9873d97e401520374ecdbd8efa5`.
SuggestionRanking accepts local keys, the engine's parsed words and the
current selection. It filters cached words by case-insensitive prefix,
excludes the exact query and local duplicates, and limits the eligible
engine rows to six in provider order. Parsing still removes invalid,
duplicate and exact-query responses and stops after six eligible words
before the ranking step. Browser converts the ranked words to URLs and
applies the result to FieldState only when no engine row is highlighted.
The last accepted answer remains in Browser for the next keystroke.

The live field characterization now selects a row after the loopback
request has started. Both inline and floating presentations exercise
retaining a highlighted engine row, applying a reply while a local row
is highlighted and excluding a local duplicate without taking a seventh
provider result. SuggestionRankingTests exercises those same inputs and
additional value-only cases without TestWorld.

The extraction adds no target, dependency, persisted value or mutable
state. EngineSuggester still runs the existing request lifecycle. Reverting
the extraction also removes its isolated suite, verification entry and the
direct SuggestionRanking comparisons in the live tests. Keep the independent
field assertions. The session lifetime changes remain in ticket 08, followed
by target extraction in S04. Hidden-application measurements remain part
of the S05 audit.

Local verification on 2026-12-22 UTC used Xcode 27.2 (27B52), Swift 6.4.2
and arm64. The two strengthened field tests passed against the starting
implementation before the extraction. SuggestionRanking typechecked
independently in Swift 6 on the macOS 14 deployment target. The final
`rtk proxy scripts/verify-search` run built Search in 26.73 s, built the
tests in 37.48 s and passed all 41 discovered tests. The seven query policy
and four ranking tests took 0.002 s and 0.001 s respectively. The engine,
row and transition suites took 16.508 s, 0.030 s and 8.250 s, comparable
to S02. SwiftLint, SwiftFormat and the seven-target dependency boundary
check passed.

The full test inventory was exercised on the same revision in two serial
processes. The initial log stopped updating while ApplePasswordsTests was
running. On interruption the buffered output recorded additional completed
cases. The remaining cases ran with unbuffered output in a fresh process.
Combined case results matched all 3,292 discovered tests exactly. Of 3,288
SearchTests, 3,225 passed, 26 skipped and 37 failed. All four
DevToolsFullUnitTests passed. QueryPolicyTests, SuggestionRankingTests,
EngineSuggestTests and SuggestionRowWordsTests passed in the full run.
OmniboxTransitionTests repeated the recorded full-suite failure of
`testBlankFieldUsesTheWindowCenterWhenRequested`. Both transition tests
passed again in a fresh process after the full run.

Thirty of the 37 failing cases were recorded during earlier migration
verification. All seven newly observed failing cases passed when rerun
in fresh processes. No new reproducible test failure was attributed to
the ranking extraction.

#### S03 ticket 08 · Window-scoped suggestion sessions

Starting revision `a29c701be4ef1e1e84b7261de42085b63637bb16`.
Each Browser assembles one private SuggestionSession with EngineSuggester
as its profile-aware request adapter. The session owns the debounce,
timeout, request identity, compatible cached answer and diagnostics. Browser
supplies query context, local keys and the latest selection, and converts the
ranked result to FieldState rows. Eligibility retains its lazy address,
shortcut and engine configuration checks. Dispatch and delivery both validate
the current input, and each update gets an identity independent of the text.
A field ending, a context change or window retirement cancels pending work and
clears incompatible answers. The transport timeout and the session timeout use
the same existing 0.8 second patience setting, and each timeout is counted once.

Controlled-time tests exercise all six delivery orders of A, B, A, the 119/120
ms debounce and 799/800 ms timeout boundaries, current context, cache reuse,
selection, failure, repeated end and two independent profiles. The live field
tests cover engine changes during a held reply and two profile proxy routes,
using inline and floating presentations. A separate test process turns on
separate profile extensions and asserts that the two windows have different
proxy owners.

S03 introduces no target dependency, global mutable state, saved format or
release-packaging change. Revert its session and Browser wiring together to
restore the old request path. The existing QueryPolicy and SuggestionRanking
remain available for S04, and Browser.engineQuestion remains a pure eligibility
entry point for the S01 characterization until its planned S05 retirement.

On 2026-12-22 UTC, Xcode 27.2 (27B52), Swift 6.4.2 and arm64, the committed
implementation typechecked the session and its domain rules in Swift 6 on the
macOS 14 deployment target. The six focused suites discovered and passed 49
tests. Incremental Search and test builds took 65.20 s and 69.41 s. The seven
query-policy, four ranking and six session tests took 0.003 s, 0.001 s and
0.005 s respectively. The 25 engine tests took 18.171 s with two additional
loopback tests, compared with 16.508 s for 23 tests in S07. The row and
transition suites took 0.029 s and 8.204 s. The distinct extension-owner test
passed again in a separate process (0.375 s). SwiftLint, SwiftFormat and the
seven-target dependency-boundary check passed. The lint baseline removed the
resolved guess() length entry and reduced the measurement of follow(). The
complexity comparison reported 1,333 inherited findings and two new advisory
findings in EngineSuggestFieldTests (452 file lines and a 52-line two-window
proxy fixture). The shared fixture keeps the setup and restoration of both
proxy routes together. No new production advisory findings appeared.

The final full run used `rtk proxy env NSUnbufferedIO=YES swift test --skip-build`.
Its case results matched all 3,300 discovered tests. SearchTests executed 3,296
cases with 3,238 passes, 26 skips and 32 failing cases (43 recorded failures,
2 unexpected). All four DevToolsFullUnitTests passed. Thirty failing cases
appear in previous S01, S02 or S07 full-run logs. The two newly observed cases,
GroupPeekTests/testAFoldedGroupsPeek and
NarrowColumnTests/testInsetsAndLightsAtEveryWidth, passed in fresh processes.
The full run passed all query policy, ranking, session, engine and row tests.
OmniboxTransitionTests repeated its known blank-field failure; both transition
cases passed again in a fresh process. The full run took 3,099 s, including a
large host elapsed-time jump during the downloads tests, so its elapsed time
is unsuitable for comparison with the previous baseline. No new reproducible
failure was attributed to the session extraction. Hidden-application workloads
remain part of the S05 phase audit.

### S04 · Enforce isolation with SwiftPM

**Depends on** — S03 and F02.

**Change** — Add SearchSuggestions and SearchSuggestionsTests to the package manifest in Swift 6 language mode. Move policy, session and ranking rules with their value types. Use Swift Testing for isolated cases. Retain the profile-aware network adapter, UI conversion and window tests in Search and SearchTests. Declare only the new dependency from Search to SearchSuggestions and the matching test dependency. Register the domain target with CI.

**Verify and accept** — Build the target alone and run its tests. Verify nonzero test discovery. Run F01 and F02 again.

Check the new library imports no UI framework or executable. Preserve ephemeral networking, cookie and credential restrictions, no caching, redirect refusal and profile routing. Ensure the Swift 5 application still builds and existing developer tools products resolve.

**Rollback** — Revert target, path, import and CI changes in one PR. Restore the working in-target session from S03.

#### S04 extraction evidence

Starting revision `1bb3c59710e5491449b8d0eb2f549a9ed37f1ab7`.
QueryPolicy, SuggestionRanking and SuggestionSession moved to the
SearchSuggestions target, built in Swift 6 mode with no dependencies. Search
and SearchTests depend on it. Its interface uses `package` access. The only
application type these rules used was Engine, so Search now passes Engine's
template expansion and host rule as operations. The session applies the host
rule to the template in its own context. EngineSuggest, EngineSuggester and
row conversion stay in Search. Search remains in Swift 5 mode.

The 17 policy, ranking and session cases moved from XCTest to Swift Testing
with their assertions intact. SwiftPM builds them as their own test bundle,
which loads neither Search nor TestWorld. The target and its tests also built
and passed in a disposable package containing nothing else. EngineSuggestTests
still exercises the real expansion, and the profile-routing test now also
asserts the cookie accept policy and the request cache policy. Existing tests
cover proxy routing, the absent cookie, credential and cache stores, and
redirect refusal. The per-request cookie flag and the refusal of
authentication challenges are unchanged and were checked by inspection only.

The boundary checker examined the real target. Adding `import WebKit` to it in
a disposable copy failed with exit status 1 and the source location. Domain
targets also may no longer import Search.

Local verification on 2026-12-22 UTC used Xcode 27.2 (27B52), Swift 6.4.2 and
arm64. `rtk proxy python3 scripts/verify-search` discovered and passed 17
module tests and 32 integration tests. EngineSuggestTests,
SuggestionRowWordsTests and OmniboxTransitionTests took 17.950 s, 0.022 s and
8.217 s, comparable to S03. The separate extension-owner test, four
DevToolsFullUnitTests, 12 checker fixtures, SwiftLint and SwiftFormat passed.
The complexity report had no new findings. The executable's minimum is macOS
14.0. DevToolsLite and DevToolsFull built, and a release build of Search with
`-Osize` succeeded. build.sh itself was not run.

The full SearchTests inventory ran in 85 groups, five processes at a time,
by invoking `xctest` directly. One group aborted in BookmarksAfterHistoryTests
because UserNotifications found no bundle for the bare `xctest` process, leaving
35 cases unrun. Those classes and every class with a failure were rerun
together through `swift test`. The combined results match all 3,279 cases:
3,245 passed, 26 skipped and eight failed. All eight failures were recorded in
earlier runs. Six newly observed failures passed on rerun. Hidden-application
measurements remain part of the S05 audit.

Revert the target, moved files, imports and check changes together to restore
S03. There is no data or release-packaging change.

### S05 · Retire temporary entry points and audit

**Depends on** — S04.

**Change** — Move remaining callers and eligibility tests off Browser.engineQuestion. Remove temporary wrappers, obsolete engineWords storage and repeated cancellation sequences where the session now owns them. Keep unrelated local history state with its owner. Expose a read-only diagnostics snapshot for the test-only suggest handler in Bench. Check Settings, both field presentations and any source-path assertions after moves.

**Verify and accept** — Run the module and focused suites, app build, dependency checks and lint. Exercise the test-only handler's edit, walk, take, esc and state actions in a disposable test run. Confirm consistent selection, URL and counters. Repeat the [baseline](../BASELINE.md) workloads. Document any unverified cases. Verify the original rule changes no longer require editing Browser. Apply the [module checklist](../DEFINITION-OF-DONE.md) and review phase 02.

**Rollback** — Revert cleanup first. If the module itself must be unwound, revert S04 before S03, keeping the characterization tests.

#### S05 audit evidence

Starting revision `1bcd82d8`. The previous stages had already removed the
engineWords storage and the old request path. This stage removes what only tests
or repetition kept alive:

| Removed | Now |
| --- | --- |
| `Browser.engineQuestion` and its free-text parameter | The session reads the field through one private input |
| `EngineSuggest.url` | Tests resolve the endpoint the application resolves, `requestEndpoint` |
| `EngineSuggest.patience` | `SuggestionSession.timeoutInterval` |
| `endSuggestions` when the site in the field changes | The following update cancels the question and drops the other context's rows |

`EngineSuggest.sendable` stays. It is the adapter that combines Search's address
recognizer with the module's text rule for the test-only handler and
EngineSuggestTests, and it holds no rule of its own. The remaining
`endSuggestions` calls cover changes that no field update follows: the field,
tab, space, window or preferences changing, and text that starts no question.
`pastSearches`, the local history read for a site, stays with Browser.

The three tests that called `engineQuestion` now observe requests from the live
field, inline and floating. They cover shortcuts, a site matching or not matching
the engine, and a single cancellation when the site changes. The profile-routing
test also clears the test endpoint and observes the field asking DuckDuckGo's
own host, through a local proxy that refuses the connection and allows no
failover. The new site and shortcut tests passed before the removal as well.

`Browser.suggestionDiagnostics` returns a copy of the counters. Their setters are
private to the session's file. The test-only handler's state now also says
whether the field is inline. `Tests/engine_suggestions.py`, against a hidden
debug build in a disposable profile, passed all 54 checks. It drives edit, walk,
take, esc and state in both presentations and checks rows, selection, destination
and counters. `Tests/site_search_suggestions.py` passed its 21 checks.

**Rule changes stay out of Browser.** Changing the length limit edited only
QueryPolicy.swift. The verbose build recompiled that file and relinked Search,
and restoring it restored the binary's hash. An eligibility, ranking or session
rule needs only the module and its tests. A rule that needs a new fact about the
window still needs Browser to supply it, and answer parsing and the endpoint
catalog remain in EngineSuggest.

##### Measurements

2026-12-22 UTC on the F00 Mac, with Xcode 27.2, Swift 6.4.2 and arm64. Before is
`65491018`, the revision F00 measured, rebuilt for this comparison. After is this
change. Timed work ran one job at a time, alternating revisions.

| Revision and workload | Before, median (range) | After, median (range) | Interpretation |
| --- | --- | --- | --- |
| Clean Search build (s) | 80.35 (79.84–83.99) | 78.62 (77.97–84.99) | No regression. Lint checks overlapped the slowest after sample. |
| Incremental build after a rule edit (s) | 25.20 (24.49–25.27) | 1.08 (1.08–1.11) | The rule no longer recompiles Search |
| Test build, one sample (s) | 108.55 | 95.82 | One sample, no conclusion |
| Focused XCTest (s) | 8.239, 22 tests | 29.494, 32 tests | Not comparable. The added tests wait for loopback replies. |
| Field rest per key (ms), six launches | 2.008 (1.966–2.110) | 1.997 (1.757–2.160) | No difference |
| Tab selection (ms), six launches | 5.986 (5.683–6.383) | 6.161 (6.033–6.260) | No reproducible regression, see below |
| Search footprint (MiB), six launches | 58.759 (58.517–58.876) | 58.838 (58.517–59.032) | Within the baseline span |

The first three launches put tab selection 0.386 ms slower, just above the
0.367 ms investigation tolerance. The series repeated in reverse order gave
0.112 ms, and the ranges of all six overlap. The Instruments SwiftUI trace and
visible first paint were not measured, so nothing is claimed about either.

Search still has 308 top-level files and 50 that extend Browser. Browser.swift
has 18,339 lines, against 18,326 at F00, and 83 `@Published` properties at both.
The phase moved the rules and request state out, not the size of the file.

##### Verification

`rtk proxy python3 scripts/verify-search` built SearchSuggestions, Search and
the tests, then passed 17 module tests and 32 integration tests.
EngineSuggestTests, SuggestionRowWordsTests and OmniboxTransitionTests took
21.658 s, 0.024 s and 8.214 s. The first grew by about 3.7 s over S04 with the
live-field cases. The separate extension-owner test, dependency boundaries (nine
targets), 18 script tests, SwiftLint and SwiftFormat passed with the lint
baseline unchanged. The complexity report has no new findings.

The full SearchTests inventory has 3,279 cases, run in 85 groups, five processes
at a time, in under seven minutes. Of these 3,238 passed, 25 were skipped and 13
failed. Ten failures were recorded in earlier runs. The other three,
`NarrowColumnTests/testLongTitleEndsAsNearTheRightAsTheIconStartsOnTheLeft`,
`TabGroupDropTests/testPositionalMovesAndSourceCleanup` and
`TwinsTests/testTwoWindowsListTheSameTabs`, passed in fresh processes. The four
DevToolsFullUnitTests passed. Afterwards only the test-only handler's state
changed. The verification script, both probes and the two Bench suites passed again.

The remaining three cases, all of BookmarksAfterHistoryTests, abort when the
class runs alone and pass after another suite in the same process. The class
never calls `TestWorld.enter`, so alone it runs outside the test world.
`65491018` aborts identically. A separate change after this audit makes the class
enter TestWorld, and it then passes alone.

##### Module checklist

| Item | Evidence |
| --- | --- |
| One owner per mutable fact | The session owns the cached answer, pending request and counters. FieldState owns the displayed rows and selection. Browser owns the field's facts and past site searches. |
| Explicit dependencies | The session receives values, a transport and a schedule. No Browser or Tab is passed. The target depends on nothing. |
| Isolated rules, integrated adapters | 17 module tests load no Search code. EngineSuggestTests covers the transport, privacy cases and both presentations. |
| Cancellation, stale results, repeated cleanup | SuggestionSessionTests, including replies delivered after cancellation and repeated end |
| Final interface used by all callers | No forwarding remains. Bench and tests read the same diagnostics copy. |
| Required checks | Passed locally. **Hosted CI has not run**, and the branch-protection setup from Phase 00 is still pending. |
| Audit repeated | This section |

Remaining risks: the full suite is not yet a reliable gate, hosted timings are
unknown, and the per-request cookie flag and refused authentication challenges
are still checked by inspection only.

##### Rollback order

Revert S05 first, then S04, then S03, one commit at a time. Each leaves a working
application and no user data to migrate. Reverting S05 restores `engineQuestion`
with the tests that call it. Keep the S01 characterization. In a
disposable checkout, reverting S04 and then S03 from `1bcd82d8` applied cleanly
and restored each parent's tree exactly.

##### Phase 02 handoff

The [roadmap](../ROADMAP.md) asks two questions before AddressSession starts.

**Can FieldState remain the sole source of displayed results?** Yes for the
address field in both presentations and the tab switcher, whose rows all pass
through `offers` and `picked`. Three things need settling first:

- App.swift and HomeTiles write `picked` directly, and Escape clears the field
  by writing `picked`, `typed` and `siteChip` in turn. Give these commands before
  moving the state.
- The field in a tab keeps its own `tabOffers` and `tabPicked`, though it shares
  `placeOffers`. The launcher
  panel also keeps its own rows and pick. Decide whether each becomes another
  AddressSession or stays apart.
- `typed` recalculates the rows in its setter, so assignment order matters.
  Characterize the order in `dismiss`, `summon` and `edit` before changing it.

**Which address commands still need the window?**

| Can move to AddressSession | Needs an operation from the window |
| --- | --- |
| Interpreting text, completion, walking rows, the site in the field, choosing the destination | Selecting or filling a tab, opening beside or in front, going to a peek, closing an empty split page |
| Resetting the field's mode and draft | Focus requests, showing internal pages, running commands, handing a link to another application |

Start by having `submit` return the chosen destination as a value and leaving the
window to carry it out. SuggestionSession should then move under AddressSession
unchanged.

# Phase 02 · Address session

## Problem Statement

One [address field](../../../GLOSSARY.md) serves ⌘T, ⌘L and ⌘K. It appears as a floating field, in the address bar or on an empty tab. Browser decides what each key does, changes tabs and clears the field in the same functions. The field's mode is spread over flags that can disagree, and assigning text recalculates the rows, so the order of assignments matters without the code saying so. A contributor cannot test where Return goes without building a window.

## Solution

Give each window one AddressSession that owns the field's mode, text, rows, selection, completion and new tab draft. It interprets input and returns a decision. The window carries the decision out and keeps tabs, focus and page navigation.

## User Stories

1. As a keyboard user, I want Return, ⌘Return and ⇧Return to go where they go today, apart from the [listed defects](#suspected-defects), so that my habits survive the change.
2. As a pointer user, I want a clicked row to go where Return would take it, so that both ways of choosing agree.
3. As a peek user, I want an address chosen over a peek to change the peek, so that the tab underneath stays as it was.
4. As a ⌘K user, I want my tab search forgotten once I pick a tab, so that it never returns as a draft.
5. As someone opening a tab in a group, I want the new tab to join that group, so that my row stays organized.
6. As someone interrupted while typing, I want the words in ⌘T and in each empty tab kept separately, so that I can resume either.
7. As a private tab user, I want words typed over a private page to stay private, so that they never appear in a regular tab or reach a suggestion provider.
8. As a multi-window user, I want typing, shortcuts and Escape to affect only the window I am using.
9. As a user of a large window, I want each key to redraw only the field and its list, so that typing stays quick.
10. As a contributor, I want to test a submission rule without a window, so that I can change it locally.

## Implementation Decisions

### Boundaries

- One session per window, for the address field only. The tab editor and the launcher keep their own state and owners.
- Code lives in `Sources/Search/Features/AddressField`. Suggestion depends on AddressCommand, which depends on Browser, so a separate target waits for the phase audit. Until then, tests that construct the session without Browser guard the boundary.
- `placeOffers` stays on Browser in this phase. The session receives it as an operation. The other two fields keep calling it unchanged.
- `destination(for:)` also serves Paste and Go, small windows, the launcher and the tab editor. It takes the site as an argument. The other callers pass none, since [D16](#d16-evidence) was fixed.
- SuggestionSession moves under AddressSession without changes to its rules.

| Owner | State |
| --- | --- |
| AddressSession | Mode, site in the field, text, rows, completion, offered site, and the new tab draft with its space and privacy |
| AddressSession, as one selection | The picked row and whether typing picked it (`pickedByTyping`), which decides whether Return takes the row and whether the field shows it |
| Browser, beside `placeOffers` | `pastSearches`. The other fields reach it through `placeOffers`, so it stays for this phase. |
| Browser, shared by several fields | `refusals`. The tab editor and Paste and Go raise it too, and tab rows read it. |
| Window | Focus requests, keys held until the field has focus, active tab, `ownBoxWatch`, `tilesHaveFocus`, carrying out decisions |
| Tab | Its own draft |

### Mode

Replace the independent flags with one value. The names are provisional.

| Mode | Carries |
| --- | --- |
| Closed | Nothing |
| Page address (⌘L) | Whether it appears as the floating field or in the address bar, whether it edits a peek, and whether it covers an extension's new tab page |
| New tab (⌘T) | The group the tab will join, if any |
| Tab search (⌘K) | Two separate facts: whether ⌘ has been held since the field was raised (`summonHeld`), and whether the list has been walked (`cycling`). Releasing ⌘ submits only after a walk. |

An empty tab shows the field while the mode is closed. Only the window knows the active tab, so it derives `fieldShowing` and `fieldMode` from the mode and that tab. Text can therefore exist while the mode is closed.

Most of these transitions start outside the field's own keys. The table describes the behavior after the [listed defects](#suspected-defects) are fixed:

| Event | Mode afterwards | Text and rows |
| --- | --- | --- |
| Space switch | Closed, with no group carried over | ⌘T words become the draft of the space being left. An arriving empty tab restores its own draft. |
| New or added split page | Closed, because the new page is empty and shows its own field | Empty |
| Page or link opens a tab in front | Closed | An empty tab being left keeps its words. ⌘K words are dropped. |
| Extension's new tab page | Page address covering that page, or Closed if the page focuses its own box | Empty |
| The edited peek goes away | Closed | Cleared |
| ⌘K dismissed on an empty tab | Closed | Words stay in the field. Rows are recalculated for an address. |

`editing` used to be true on an empty split page and after a switch to a space with an empty tab in front. Both are Closed since [A03c](#a03c-evidence). The window is drawn the same, but [some actions changed](#closed-on-an-empty-page).

### Commands

Callers use commands such as opening a mode with its text, typing, walking, clearing the selection and closing. Opening sets the mode and text together and calculates the rows once. Text, rows and mode are read-only outside the session. Tests that assign them move to the same commands in the task that removes the setter.

### Decisions

1. The session computes a decision without changing any state. The decision carries every fact the window needs, including the group and whether an address was typed or guessed.
2. The window carries it out.
3. The field is cleared according to the path taken.

Window operations read the field and write it. `open` uses the new tab mode and group, then closes and empties the field. `show` reuses an empty tab only when no text is typed, and may call `dismiss`. `select` may save the draft of the tab being left and load the draft of the tab arriving. `fill` empties the field. A change of tab or split can also close a peek's field through `followPeek`.

An unconditional clear after step 2 could therefore erase the arriving tab's draft. Each path states whether its operation has already cleared or refilled the field. Test every path against a destination tab that holds a draft. Preserve each path's order until its operation takes these facts as arguments.

### Observation

Follow [ADR 0002](../../adr/0002-state-ownership.md) and use `@Observable`. Browser stays an ObservableObject. Change the mechanism in A04, before the owner changes in A05, so that each can be reverted alone.

A probe on 2026-12-22, built for macOS 14 and run on macOS 27.3, placed an `@Observable` session behind computed properties of an ObservableObject window. Text changes updated only the AppKit field and the views that read the text. Mode changes updated only the views that read the mode. The probe is not in the repository, and behavior on macOS 14 itself is unverified.

Two risks remain. Some views may refresh today only because an unrelated `editing` change redraws the window. Menus follow Browser through `Front`, which will no longer hear mode changes. No menu item that reads the mode was found, so A04 confirms this.

## Suspected Defects

Two independent reviews and a further reading of the code found these on 2026-12-22. A01a [reproduced D03 and D04](#a01a-evidence) and found D07. A01b-1 [reproduced D02 and D05](#a01b-1-evidence) in its area and found D08a–D08f. A01b-2 [reproduced D01, and its parts of D02, D05 and D06](#a01b-2-evidence), and found D09. A01c [reproduced the rest of D06](#a01c-evidence) and found D10–D15. **D01–D07 are therefore all confirmed.** A02 found D16, since confirmed. The maintainer has yet to confirm D08a–D15. Confirmed defects are fixed one per PR before A02, starting with D01.

| ID | Suspected behavior today | Intended behavior |
| --- | --- | --- |
| D01, [fixed](#d01-evidence) | `dismiss` keeps ⌘T words typed over a private page. The next ⌘T over a regular page restores them, where eligible words can reach the suggestion provider. | A private draft returns only in a private context. A draft returns only in the space where it was typed. |
| D02, [fixed](#d02-evidence) | Leaving an empty tab loses its words through `focusPane`, a space switch, `open` in front (including `arrive`), `reopen` and a window opened by a page | Leaving an empty tab always keeps its words, and returning restores them. ⌘K words are not kept. |
| D03, [fixed](#d03-evidence) | Over a peek, a clicked row, ⇧Return, and Return in ⌘L raised after words in ⌘K all change the page underneath | Every choice made in the peek's field changes the peek |
| D04, [fixed](#d04-evidence) | ⇧Return in ⌘K replaces the page, while Return opens a new tab | ⇧Return opens its search in the tab where Return would |
| D05, [fixed](#d05-evidence) | Words used in ⌘K to pick a tab, and commands such as "settings" or "new tab", stay behind as a draft | Picking a tab or running a command leaves no draft |
| D06, [fixed](#d06-evidence) | A space switch leaves ⌘T or ⌘K active, with a group from the previous space. ⌘K can also stay active while the field is closed, which disables the ⌃Tab switcher. | A space switch closes the field. A closed field is in no mode. |
| D07, [fixed](#d07-evidence) | ⌘Return in ⌘T with a site in the field opens its tab behind, in the page's group. Without a site it opens in front, in no group. | ⌘Return in ⌘T opens in front, in no group, with a site or without. In a field raised for a group, the tab joins that group. The maintainer confirmed this on 2026-12-22. |
| D08a | With tab groups on, the empty tab that the last closed page leaves in floating mode drops out of the row when any tab is added, taking its words. If it stays in front, Return sends the first tab, such as a pin, to the typed address. | The tab stays in the row, its words with it, and Return fills it. Not yet confirmed. |
| D08b | Moving a tab to a window that holds nothing else but pins and empty tabs closes the empty ones, words included | An empty tab holding words stays. Not yet confirmed. A01c found the same path as D12, so one fix covers both. |
| D08c | Going back to the empty half of a pair from its other page restores the words without the open tabs that match them | The rows are those of the half gone to. Not yet confirmed. |
| D08d | Words in an empty tab, ⌘K, then ⌘T: the tab is used again and the words are lost | For the maintainer: keep the words, or treat them as ⌘K's |
| D08e | Words in ⌘T's floating field are lost when another tab is selected or a link arrives | For the maintainer: keep them for the next ⌘T, or accept the loss |
| D08f | A bookmark, or an extension's search, replaces an empty tab that holds words. A link from another app opens beside it. | For the maintainer: open beside it, or accept the loss |
| D09 | A bookmark whose address holds a name and password shows both in the field's list, and in the field once its row is walked to. [Found by A01b-2](#a01b-2-evidence), for the maintainer to confirm. | The field never shows them, as with ⌘L |
| D10 | A letter typed within about 40 ms of ⌘L, ⌘T or ⌘K over a page is selected when the field asks for the keys a second time. The next letter replaces it. | Letters typed early stay, and the next one follows them |
| D11 | ⌘K pressed twice on an empty tab leaves ⌘K's rows and picked row under the tab's own field. Return then goes to an open tab, even with nothing typed. | The rows are the address field's again, with none picked |
| D12 | A tab moved into a window whose only tab is an empty one closes that tab, with the words typed in it | The same as D08b, which also covers a window with pins |
| D13 | When a window's only tab moves to another window, and is not private ([D01](#d01-evidence)), the field stays behind over the new empty tab with its mode and words. A moved empty tab arrives without its words. | The field closes, and an empty tab's words go with it |
| D14 | "red" in ⌘L, then ⌘K, still offers Reddit. Tab puts the site in tab search and clears the words. | ⌘K offers no site |
| D15, [fixed](#a03a-evidence) | ⌘L over a peek, then ⌘K, then the peek goes: ⌘K's field closes and its words are lost. Without ⌘L first, it stays. | A peek closes only the field that edits it |
| D16, [fixed](#d16-evidence) | A site left in the address field also takes words given elsewhere: Paste and Go, the tab editor, a small window's Paste and Go, and the launcher raised over another app. They are searched for on that site. [Found by A02](#a02a-evidence). | Only the address field searches its site. The maintainer confirmed this on 2026-12-23. |
| D17, [fixed](#d17-evidence) | Return refused in ⌘K ends ⌘K but leaves the field up, so the next Return replaces the page. [Found by A02](#a02b-evidence). | A refusal leaves ⌘K as it was, as for ⇧Return. The maintainer confirmed this on 2026-12-23. |
| D18, [fixed](#a03a-evidence) | A walk down ⌘K's list outlives ⌘K: with ⌘ still down, ⌘T and then letting go of ⌘ opens an empty tab. [Found by A03](#a03a-evidence). | Letting go of ⌘ takes a row only in ⌘K |

Moving words between ⌘T, ⌘L and ⌘K with those keys is deliberate and stays. So is moving ⌘L words to a private tab in another window when new tabs are private, which `new_tabs_private.py` checks. An existing ⌘T draft is dropped when ⌘T is pressed with words already in ⌘L or ⌘K. Record that as current behavior.

## Testing Decisions

Drive isolated tests through commands and decisions. Use synthetic text and local fixtures. Keep the existing window suites, including AddressLineLaunchTests, FloatingAddressCommandTests, SummonHeldTests, PeekAddressTests, ReturnTakesTopTests and EngineSuggestTests.

| Case | Expected evidence |
| --- | --- |
| Return, ⌘Return, ⇧⌘Return, ⇧Return and click in every mode, with and without a peek | Destination, tab, foreground state and group match A01, apart from fixed defects |
| Picked row, completion, command, internal page, other application's link, refused text | One decision for each, with no state change |
| ⌘T, ⌘L and ⌘K pressed over each other | Typed words are carried. An address supplied by ⌘L is not. |
| ⌘K pressed once and released, pressed again while ⌘ is held, and raised from the menu | Only a walk submits on release |
| Escape and closing, with a site, an empty split page and an empty tab | The same steps in the same order |
| Every way of leaving an empty tab with words, then returning | The words are back, and the destination tab's own draft is intact |
| ⌘T over a private page, Escape, then ⌘T over a regular page and in another space | No words restored and no suggestion request |
| Two windows | Mode, text, selection, drafts and focus stay independent |
| Private tab, private window, separate spaces | No suggestion requests and no history from another space |

Tests in SearchTests use XCTest, because `verify-search` disables Swift Testing for that target. Use Swift Testing if the rules later get their own target. Every task adds its new suites to `SUITES` in `scripts/verify-search`, so that local and hosted checks run them. Review the hosted job's 20-minute timeout when the list grows.

Cover ⌘T, ⌘L, ⌘K, Escape and Return in a hidden debug build. A person checks real key focus after A05 and again in A07, because hidden scenarios cannot. Start an isolated visible copy with `SEARCH_PROBE=address ./fresh.sh`, open two windows, and in each try ⌘T, ⌘L, ⌘K, typing straight after the key, Escape and Return while the other window holds different words. Record the macOS version and result.

## Regression Gate

Every task that changes application code, including a defect fix, starts with this gate. Production code changes only after it passes. The tests land first, in their own commit.

1. **Trace the calls.** Start from each function, property and type the task will touch. Follow callers up to a key, menu, click, script message or timer, and follow callees down to a saved file, history, network request, web view or another window. Include property observers, `didSet`, Combine subscriptions, closures, notifications, delayed work and SwiftUI bodies. Text search alone misses indirect calls, so read each branch.
2. **Record the map.** For each path note the state read, the state written, the order and the visible result. Mark a path dangerous if a mistake could lose words or tabs, open the wrong place, expose private data, cross a window, space or profile, or leave the keyboard without a target.
3. **Find the existing tests.** Name the XCTest, Swift Testing or `Tests/*.py` case that protects each path. Read its assertions. A test that merely runs the code does not count, and neither does one that fails in the [A00](#a00--prepare-the-ground) run.
4. **Fill the gaps.** Write a test for every dangerous path without one and for each branch the task will change. Assert what a person or a caller can observe, so the test survives the refactor. Use a hidden debug build for key routing that XCTest cannot reach.
5. **Prove the tests.** They pass on unchanged application code. Then break each dangerous path on purpose in a disposable worktree and confirm that a test fails. One worktree may be reused if the source is restored between breaks. Never break the working copy.
6. **Refactor.** Do not edit the assertions from this gate in the same task. Moving a test to a new interface may change how it calls the code, not what it expects.
7. **Repeat.** Run the gate's tests, the affected suites and scenarios, and `verify-search`. Trace again and account for every caller found in step 1.

**Limits.** Stop tracing where a call leaves the address field's state and enters code the task does not change. A path found outside the task goes into the map for the task that owns it.

**Defect fixes.** The surrounding tests pass before the change, as in step 5. One named test for the defect fails before the fix and passes after it. That expected failure does not stop the work. Commit it with the fix, so that every revision passes.

**Seams.** A dangerous path that cannot be tested may need a small opening for tests. Make it a separate change with no effect on behavior, protected by the existing suites and `verify-search`, before the task that needs it. If a seam is impractical, ask the maintainer to accept a manual check.

Stop and report before refactoring when any other new test fails on unchanged code, or a dangerous path has neither a test nor an agreed manual check. Compare failures with the list from A00 and rerun new ones in a fresh process before calling them unrelated.

Put this table in the task's evidence section:

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |

### Starting map

Traced by reading on 2026-12-22 at `0f5fda5f` and corrected after two reviews. It is a starting point for step 1, not a replacement. Confirm the coverage in step 3.

| Dangerous path | What can break | Known coverage | Task |
| --- | --- | --- | --- |
| `submit` → `goFromField` → `open(loose:)` → `launchGroup` | The new tab lands in the wrong group or place | `new_tab_in_group.py` | A01a |
| `take` → `open` or `Tab.go`, without `goFromField` | A clicked row skips the peek and the typed address facts | EmptyHalfOpenTabsTests in part | A01a |
| `submit`, `take` → `fill` | An empty split page is replaced by the wrong tab | EmptyHalfOpenTabsTests | A01a |
| `edit`, `submit`, `take`, `submitToShiftEngine` → peek | The page under a peek is replaced | PeekAddressTests and `peek_cmd_l.py`. No clicked row or ⇧Return. | A01a |
| `submitToShiftEngine` | Words reach the wrong engine or replace the page | `shift_return.py`, no XCTest | A01a |
| `goFromField` → `typedAddress`, `dnsRetry`, `httpsGuess` → history | A typed address is remembered or retried wrongly | DNSRetryTests, TypedAddressHistoryTests | A01a |
| `submit(address:)` from Paste and Go in the field | The address opens in the wrong tab | TypedAddressHistoryTests, for history only | A01a |
| `landSummon` when ⌘ is released | A tab opens without a walk, or a walk does not submit | SummonHeldTests, `field_keys.py` | A01a |
| `dismiss` → `launchDraft` → `launch`, `launchPrivate` → `guess` | Private words appear in a regular tab and can be sent | None found | A01b-2 |
| `newTab`, `addBlankPrivateTab` → `holdsWords` | An empty tab with typed words is reused and the words are lost | NewTabAndEscapeTests, `new_tab_escape.py` | A01b-1 |
| `dropIdleBlanks`, `launchPrivate` → `isIdleBlank` → `close` | A tab with a draft is closed | NewTabsPrivateTests, without a draft | A01b-1 |
| `activeID.didSet` → floating placeholder → delayed removal | A tab is removed after its text is cleared too early | LastTabNewTabTests, including a draft | A01b-1 |
| `select`, `keepDraft` → `Tab.draft` | Words move to the wrong tab, or ⌘K words are kept | NewTabAndEscapeTests, LastTabNewTabTests in part | A01b-1 |
| `focusPane` | Words are lost. Text is set before the active tab changes, so rows are calculated for the tab being left. | None found | A01b-1 |
| `Spaces.enter` | Words are lost and the mode survives the switch | None found | A01b-2 |
| `arrive`, `open` in front, `reopen`, `webView(_:createWebViewWith:)` | A new tab opens and the words in the empty one are lost | MarkdownRoutingTests and PeekStackTests, without typed words | A01b-1 |
| `openTile`, `openBookmark`, `visit` | Words are lost, or the page opens in the wrong tab | HomeTilesTests and TilePinTests in part | A01b-1 |
| `show(InternalPage)` → `typed`, `launching`, `dismiss` | Settings replaces a tab holding words, or its command stays as a draft | None found | A01b-2 |
| `bookmarkCurrent` → `launching`, `typed`, `launchDraft` | The page under the field is bookmarked instead of the typed address | BookmarkFolderMemoryTests covers an address typed in ⌘T | A01b-2 |
| `copiedFieldAddress`, `addressForField` | A name and password in an address are shown or copied | AddressLineLaunchTests in part | A01b-2 |
| `typed` → `guess` → SuggestionSession, `searchedBefore`, `recentPlaces` | Private text is sent, or another space's history appears | EngineSuggestTests, `engine_suggestions.py` | A01b-2 |
| `typed` → `warmBlank` → `Tab.web` | A web view is created twice, early or not at all | None found | A01b-1 |
| `App.take` Escape chain → direct writes, `dismiss`, `select`, `close` | Escape closes the wrong thing or a tab with words. On an empty tab it clears ⌘K's words without leaving ⌘K. | NewTabAndEscapeTests, `escape_stops.py`, `new_tab_escape.py` | A01c |
| `closeFront` | ⌘W closes the page instead of the field | CloseKeysTests, `field_close.py` | A01c |
| `lockSiteOffer` and removing the site | Tab or Delete loses words or searches the wrong site | EngineSuggestTests and AddressTests in part | A01c |
| `focusRequest`, `holdKey`, `fieldFocused` | First letters go to the page or disappear | NewTabFieldFocusTests, which has a recorded failure, and `field_keeps_keys.py`. No XCTest calls `holdKey`. | A01c |
| `coverExtensionNewTab`, `watchOwnBox` | The field opens or closes late over an extension's page | None confirmed | A01c |
| `startSplit`, `addPaneToSplit` | The field appears in the wrong half | EmptyHalfOpenTabsTests in part | A01c |
| `followPeek` → `putAwayPeekField` | The field closes in the middle of another change | PeekAddressTests in part | A01c |
| `finishMove`, `Browsers.rehost`, Twins → `editing`, `activeID` | A field closes or keeps words in the wrong window | None found. Reviewed only in part. | A01c |

## Out of Scope

Moving the tab editor or the launcher into the session, extracting `placeOffers`, a new SwiftPM target, converting Browser to Observation, changing ranking or network policy, and redesigning the field.

## Further Notes

**Status** — Design agreed on 2026-12-22 and revised the same day after two independent reviews. The [starting state](#a00-evidence) is recorded and A01's tests are in place. D01–D07, D16 and D17 are fixed. A02 is done: every key and click that chooses a destination in the window's address field [goes through one decision](#a02b-evidence). A03 is done: [the mode is one value](#a03a-evidence), and [the keys](#a03b-evidence) and [every other caller](#a03c-evidence) change it through commands. A04 is done: [the field's state is observed by property](#a04-evidence). A05 is done: AddressSession owns [the field's state](#a05a-evidence) and [the new tab draft](#a05b-evidence), and the [first focus check by hand](#a05c-evidence) found no failure. A06 is next. The [hosted runner](#hosted-runner) is short of capacity. Follow the [specification](../SPEC.md) and [completion checklist](../DEFINITION-OF-DONE.md). See the [Phase 01 handoff](01-suggestions.md#phase-02-handoff).

Use one branch and one reversible PR per task, from and into the development fork's `develop`. Each PR passes the [regression gate](#regression-gate), `rtk proxy python3 scripts/verify-search`, the affected suites, dependency boundaries, SwiftFormat and SwiftLint locally, and records its hosted status. Update the architecture map in every task that moves a responsibility. To revert a task after later ones have landed, revert the later ones first.

**Hosted checks.** The phase closes after `search-verification` and `swift-format` pass on its final revision. On 2026-12-22 `swift-format` passed on `0f5fda5f`, while `search-verification` has never started. GitHub had no machine for it in five attempts, which is [a capacity shortage](#hosted-runner) rather than a restriction on the fork. That does not block a task. If the job still cannot start by A07, the maintainer chooses another runner or accepts recorded local evidence. No hosted job runs strict SwiftLint, so lint evidence is local.

### A00 · Prepare the ground

**Depends on** — Phase 01.

**Change** — Record the starting revision and the evidence later tasks compare with. No application code changes.

- Run the complete test inventory. Record every failing case by name and rerun each in a fresh process. The Phase 01 record names no complete list, and Sources and Tests changed in 98 files after it.
- Record redraw counts for ten typed letters and for ⌘T, ⌘L and ⌘K, using the test-only `bodies` command, which reads and clears the `Bench.count` counters. Include `content`, `window`, `sidebar`, `tabbar` and `row`. The `passes` command and SpeedBenchTests count `browser.objectWillChange`, which will miss `@Observable` changes, so they cannot stand in for this.
- Record field time per key with the [baseline](../BASELINE.md) procedure.
- Check whether the fork can use the `xcode-27` runner.
- Correct the hosted lint description in VERIFICATION.md and ARCHITECTURE.md.

**Verify and accept** — Failures, counts, commands, host and toolchain are recorded here.

**Rollback** — Revert the documents and `Tests/field_redraws.py`.

#### A00 evidence

Recorded on 2026-12-22 at `42ecd071`, whose application and test sources are those of `0f5fda5f`. Mac15,6, Apple M3 Pro (11 CPUs, 18 GiB), macOS 27.3 (26C62), Xcode 27.2 (27B52), Swift 6.4.2 (swiftlang-6.4.2.1.9), arm64. SwiftPM debug configuration in a disposable worktree outside the home folder, with the application signed ad hoc. No application code changed.

##### Test inventory

The inventory has 3,410 cases: 3,389 in SearchTests, 17 in SearchSuggestionsTests and 4 in DevToolsFullUnitTests. The two smaller targets passed. SearchTests ran as in Phase 01, in 85 groups of classes, five processes at a time, in 380 s. Of its cases **3,341 passed, 26 were skipped and 22 failed**. None aborted or went unrun. Each failing case then ran alone in a fresh process.

| Failing cases | Alone | Same group again |
| --- | --- | --- |
| `AgentTrustTests/testOnlyAlwaysTickedAgainLiftsIt`<br>`AgentTrustTests/testTheSwitchForgetsWhenTurnedOffOrOn`<br>`BookmarkMenuEverywhereTests/testTheDropdownAndTheManagerUseTheBarsMenu`<br>`FollowFileTests/testOnlyTheLookAndLayoutAreReadAgain`<br>`OptInTests/testCardAndWelcomeMarkItShown` | **Failed** | Not repeated |
| `ExtensionPinnedTabTests/testAnExtensionsPinIsForThisRunOnlyAndNeverSaved`<br>`TabShortcutHintTests/testFoldedGroupHoldingNoPageIsPassedOver`<br>`UpdateNoticeTests/testDrawnOnlyWhileAnUpdateWaits`<br>`SidebarMergeTests/testCarriedThroughWithoutStoppingOnlyMoves`<br>`SidebarMergeTests/testEscapeCallsItOff`<br>`SidebarMergeTests/testHeldOverTheRightOfATabSplitsWithItOnTheRight`<br>`SidebarMergeTests/testMovedAcrossToTheLeftTakesTheLeft`<br>`SidebarMergeTests/testOntoAHalfOfAPairJoinsItBesideThatHalf`<br>`SidebarMergeTests/testSwitchedOffHeldOverAMiddleOnlyMoves`<br>`SidebarMergeTests/testTheMiddleHoldsTheRowsPlace`<br>`SidebarMergeTests/testWithoutSideBySideThePairIsStillMade` | Passed | Failed |
| `HistoryLoadingTests/testClearDuringLoadingWinsAndTheNextVisitIsKept`<br>`HistoryLoadingTests/testCorruptFileIsQuarantinedBeforeEarlyVisitIsWritten`<br>`HistoryLoadingTests/testEarlyChangesWaitForTheFileAndReplayInOrder`<br>`HistoryLoadingTests/testHistoryInitTiming`<br>`HistoryLoadingTests/testInitReturnsBeforeLoadingAndKeepsAnEarlyVisit`<br>`HistoryLoadingTests/testRetirementDuringLoadingNeverRestoresTheFile` | Passed | Passed, once `.build` existed |

- **The first five are the only failures that reproduce alone.** All five are in the [F00 list](../BASELINE.md#existing-failures). The other 26 cases on that list passed here, including the NewTabFieldFocusTests case and the OmniboxTransitionTests case. They have failed before, so a later failure of one is not by itself new.
- The next 11 fail when they share a process with the classes in their group. Their classes pass when run alone.
- **The six HistoryLoadingTests failures came from this worktree, not the application.** Their fixture writes into the checkout's `.build`, which a build with `--scratch-path` never creates. Another test created it later in the run. With `.build` removed all six fail again, and with it present they pass. The commands below create it first, so expect 16 failures from them.
- None of the 22 belongs to a suite named in the [starting map](#starting-map).
- Skipped: SPEED_OUT not set (13), no package named by SEARCH_TEST_DEVTOOLS (8), and one each for on-screen tests, a checkout outside the home folder, Claude, Node and a WebKit file pattern.

To tell a new failure from an old one, run the case alone. If it fails and is not one of the first five, treat it as new and check it on `42ecd071`. If it passes alone, run its group on both revisions. Adding a class moves others to different groups, so give both revisions the same list.

<details>
<summary>Commands</summary>

```sh
run=$(rtk mktemp -d /tmp/search-a00.XXXXXX)
rtk git worktree add --detach "$run/src" 42ecd071
cd "$run/src" || exit 1
rtk mkdir -p .build
rtk proxy swift build --product Search --scratch-path ../b
rtk proxy swift build --build-tests --scratch-path ../b
rtk sed 's|^SWIFTFLAGS=.*|&; SWIFTFLAGS+=(--scratch-path ../b)|' build.sh > a00-build.sh
rtk env SEARCH_SIGN_IDENTITY=- bash a00-build.sh debug
rtk proxy swift test list --skip-build --scratch-path ../b > ../inventory.log
rtk proxy swift test --skip-build --scratch-path ../b --disable-xctest --filter '^SearchSuggestionsTests\.'
rtk proxy xcrun xctest ../b/out/Products/Debug/DevToolsFullUnitTests.xctest
rtk proxy python3 - <<'PYTHON'
import re, subprocess
from concurrent.futures import ThreadPoolExecutor
BUNDLE = "../b/out/Products/Debug/SearchTests.xctest"
END = re.compile(r"Test Case '-\[SearchTests\.(\S+) (\S+)\]' (passed|failed|skipped)")
cases = [line.strip().removeprefix("SearchTests.") for line in open("../inventory.log")
         if line.startswith("SearchTests.")]
classes = list(dict.fromkeys(case.split("/")[0] for case in cases))
def run(names):
    chosen = ",".join(f"SearchTests.{name}" for name in names)
    out = subprocess.run(["xcrun", "xctest", "-XCTest", chosen, BUNDLE],
                         capture_output=True, timeout=900)
    text = (out.stdout + out.stderr).decode(errors="replace")
    return {f"{suite}/{case}": result for suite, case, result in END.findall(text)}
with ThreadPoolExecutor(5) as pool:
    results = {}
    for part in pool.map(run, [classes[i::85] for i in range(85)]):
        results.update(part)
    failing = [case for case in cases if results.get(case) not in ("passed", "skipped")]
    for case, alone in zip(failing, pool.map(lambda case: run([case]), failing)):
        print(case, results.get(case, "unrun"), "alone:", alone.get(case, "no result"))
PYTHON
```

For the last column, call `run(classes[i::85])` for each group `i` that held a failing case. For a class alone, or a single case, pass its name:

```sh
rtk proxy xcrun xctest -XCTest SearchTests.SidebarMergeTests ../b/out/Products/Debug/SearchTests.xctest
```

</details>

##### Redraw counts

`rtk proxy python3 Tests/field_redraws.py` presses each key over three open pages in a hidden debug build, then types one letter and ten more, and reads `bodies` after each step. Suggestions from an engine are off. Three launches of each layout gave identical counts, and so did repeated runs. The probe drives `build/Search.app` in its own checkout and is newer than `42ecd071`, so copy it into a worktree of an older revision. With nothing pressed, every count is zero.

| Step | `content` | `window` | `sidebar` | `tabbar` | `row` |
| --- | ---: | ---: | ---: | ---: | ---: |
| ⌘K, ⌘L or ⌘T, tabs down the side | 2 | 2 | 2 | 0 | 0 |
| ⌘T on an empty tab, tabs down the side | 2 | 2 | 2 | 0 | 4 |
| ⌘K, ⌘L or ⌘T, tabs across the top | 2 | 0 | 0 | 2 | 0 |
| Focus request and one letter, tabs down the side | 1 | 1 | 1 | 0 | 0 |
| The same on an empty tab | 1 | 1 | 1 | 0 | 2 |
| Focus request and one letter, tabs across the top | 1 | 0 | 0 | 1 | 0 |
| Focus request and ten letters, tabs down the side, empty tab included | 1 | 1 | 1 | 0 | 0 |
| Focus request and ten letters, tabs across the top | 1 | 0 | 0 | 1 | 0 |

The counts with the address bar in sight, where ⌘L appears in it, equal those without it. ⌘T was measured as the floating field in every layout but the empty tab's. Each key also draws `app` once and, with tabs down the side, `map` twice.

One letter and ten cost the same single pass, so **further letters already draw none of the five views**. The pass most likely comes from the focus request the probe makes before typing, which changes a published property of Browser. That request was not measured without a letter. The first letter on an empty tab also draws two rows. With suggestions off, A04 should therefore expect fewer draws for ⌘T, ⌘L and ⌘K, not for typing. The counters do not cover the field and its list, which have none.

##### Field time per key

Field step of the [baseline procedure](../BASELINE.md#hidden-application): `coffee shop near` typed into a fresh hidden world with `SEARCH_MEASURE` on and suggestions off, taking the median time until the run loop rests. Six launches, one at a time, before the test runs. Tab switching and memory follow typing there, so leaving them out does not affect it.

| Launches in order (ms) | Median | Range | Span |
| --- | ---: | --- | ---: |
| 2.321, 2.054, 2.004, 2.027, 2.104, 1.935 | 2.041 | 1.935–2.321 | 0.386 |

```sh
rtk env PYTHONPATH=Tests python3 -u - <<'PYTHON'
import statistics
import split_view as sv
for run in range(6):
    sv.use(f"a00-{run}")
    try:
        sv.setup()
        sv.launch(measure=True)
        assert not sv.cmd({"do": "suggest", "on": False})["on"]
        keys = sv.cmd({"do": "field", "text": "coffee shop near", "type": True})
        assert keys["typed"] == "coffee shop near"
        print(statistics.median(k[1] for k in keys["ms"]))
    finally:
        sv.quit()
        sv.wipe()
PYTHON
```

The tolerance for later tasks is the F00 baseline's span of **0.501 ms**. Phase 01 ended at 1.997 ms (1.757–2.160), so this is within tolerance of that record. Compare revisions side by side on this Mac, as the baseline requires, rather than against this table alone.

##### Hosted runner

Checked on 2026-12-22. **Nothing found bars the fork from `xcode-27`, but no job has yet been given one.** The fork is public with Actions enabled, and GitHub [lists the label](https://github.com/actions/runner-images#available-images) as a standard arm64 runner. Its image has Xcode 27.2 (27B52), the toolchain used here, on macOS 27.0.1.

| Requested (UTC) | `xcode-27` | `macos-15`, same push |
| --- | --- | --- |
| 12:49 | Never acquired | Neither job acquired |
| 13:34 | Never acquired | One of two acquired |
| 13:50 | Never acquired | Not acquired |
| 14:49 | Never acquired | Acquired after 10 minutes |
| 17:23 | Never acquired | Not requested |

Each failure ended after 15 minutes with "The job was not acquired by Runner of type hosted even after multiple attempts". The first row is [run 51061609893](https://github.com/ilyabayel/Search/actions/runs/51061609893), the others are attempts of [run 51070763128](https://github.com/ilyabayel/Search/actions/runs/51070763128). GitHub attributes this to [a shortage of macOS arm64 machines](https://github.com/actions/runner-images/issues/15291) and says that repeating a job does not reliably help. Whether the job passes on that image, and within its 20 minutes, is therefore still unknown.

`macos-26` is no substitute. It offers Xcode 26.6 at most, and GitHub reports the same shortage there. Retry with `rtk proxy gh run rerun 51070763128 -R ilyabayel/Search --failed`, or read the result of the next push.

### A01 · Capture current behavior

**Depends on** — A00.

**Change** — Complete steps 1–5 of the regression gate for the [starting map](#starting-map) and the test matrix, and record the result here. Reproduce or rule out the [suspected defects](#suspected-defects). Limit the work to the listed rows and leave newly found paths to the task that touches them. Submit four PRs, which may proceed in any order:

| PR | Area | Defects |
| --- | --- | --- |
| A01a | Return, ⌘Return, ⇧⌘Return, ⇧Return, click, commands, groups and peeks | D03, D04, D07 |
| A01b-1 | Drafts, leaving and reusing empty tabs | D02 apart from the space switch, and D05 for picked tabs |
| A01b-2 | Privacy, spaces, commands and internal pages | D01, the space switch in D02 and D06, and D05 for commands |
| A01c | Escape, ⌘W, site, focus, splits, extension pages and two windows, with the order of steps in `dismiss`, `summon`, `edit` and `launch` | The rest of D06 |

**Verify and accept** — The new cases pass on unchanged application sources and run in `verify-search`. Each dangerous path has a test shown to fail when that path is broken. Report a reproduced defect instead of recording it as expected behavior.

Fix each confirmed defect in its own PR before A02, D01 first. These fixes change what a person sees, so each PR states the behavior before and after.

**Rollback** — Revert the tests. Revert each fix independently.

#### A01a evidence

Recorded on 2026-12-22 on the application sources of `42ecd071`, with the [A00](#a00-evidence) host and toolchain. No application code changed.

**D03 and D04 are confirmed, and D07 is new.** On unchanged code:

| ID | Steps | Result today |
| --- | --- | --- |
| D03 | ⌘L over a peek, then click a row | The page under the peek goes there and the peek stays |
| D03 | ⌘L over a peek, then ⇧Return with an engine set for it | The page under the peek shows the search |
| D03 | ⌘K over a peek, type an address, ⌘L, Return | The page under the peek goes there. `edit` leaves `editingPeek` unset when it carries words over. |
| D04 | ⌘K over a page, type words, ⇧Return | The page is replaced and no tab opens |
| D07 | ⌘T over a grouped page, a site in the field, type words, ⌘Return | The tab opens behind, in the page's group. `submit` sends ⌘T's ⌘Return down its own path only without a site. |

None is recorded as expected behavior. No committed test asserts them, and the matrix leaves out those cases. Each fix brings its own test.

##### Map

Callers found: Return through the field's delegate, ⌘Return, ⇧⌘Return and ⇧Return through the window's key monitor in App.swift, the field menu's Paste and Go, a click on a row in Omnibox.swift, ⌘ released in App.swift, and the test-only Bench commands. AST is short for AddressSubmissionTests and ASKT for AddressSubmissionKeysTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `submit` → `goFromField` → `open(loose:)` | The tab lands in the wrong group or place, or the page is replaced | `newtab_floating_group.py`, ⌘T only | AST `testFrom…` for each mode, `testOutOfAGroupTheTabComesAfterThePage`, `testATabBehindMayWaitToLoad` | Yes, apart from D07 |
| `newTab(inGroup:)` → `launchGroup` → `open` | The tab misses its group, or a later one joins it | `new_tab_in_group.py`, Return only | AST `testTheGroupTheFieldWasRaisedForGetsTheTab`, `testTheGroupIsForgottenWithTheField` | Yes |
| `take` → `open` or `Tab.go` | A click goes elsewhere than Return | None | AST `testAPlaceClickedGoesWhereReturnTakesIt`, `testTabSearchsOwnWordsClickedOrReturned` | Yes |
| `submit`, `take` → open tab | The page opens twice | AddressLineLaunchTests in part | AST `testAnOpenTabPickedIsGoneTo` | Yes |
| `submit`, `take` → `fill` | The wrong page fills an empty half | EmptyHalfOpenTabsTests | AST `testCommandReturnOnAnOpenTabLeavesTheEmptyHalf`, `testAnAddressFillsTheEmptyHalf` | Yes |
| `edit` → `submit`, `submit(address:)` → peek | The page under a peek is replaced | PeekAddressTests, `peek_cmd_l.py` | AST `testThePeeksFieldChangesThePeek`, `testANewTabOverAPeekLeavesBothPages`, `testCommandTOverAPeekLeavesBothPages` | Yes, apart from D03 |
| `submitToShiftEngine` | Words reach the wrong engine or place | `shift_return.py` | AST `testShiftReturn…` | Yes, apart from D03 and D04 |
| `goFromField` → `typedAddress`, `dnsRetry`, `httpsGuess` | An address is remembered or retried wrongly | DNSRetryTests and TypedAddressHistoryTests, below the field | AST `testAnAddressTyped…`, `testAnAddressFinishedInGrey…`, `testNothingIsRemembered…`, `testAPrivateTabKeepsNoTypedAddress` | Yes |
| Paste and Go → `submit(address:)` | The address opens in the wrong tab | TypedAddressHistoryTests, history only | AST `testFrom…`, `testAPastedAddressIsTypedButNoGuess`, ASKT `testPasteAndGoSendsThePageThere` | Yes |
| ⌘K again → `stepSummon`, ⌘ released → `landSummon` | A tab opens without a walk, or a walk opens none | SummonHeldTests, `field_keys.py` | AST `testLettingGo…`, `testAWalk…`, SummonHeldTests `testLettingGoOfCommandEndsTheWalk`, and a stronger `testCommandKHeldStillWalksTheList` | Yes |
| Command, internal page, other application, site, refused text | The page is replaced instead | None | AST `testACommandOr…`, `testACommandClicked…`, `testAnotherAppsLink…`, `testTheSiteInTheField…`, `testNothingTypedIsRefused`, `testReturnInAnEmptyFloatingField…` | Yes |
| Keys and click → their function | A key does nothing or another key's work | `field_keys.py`, `shift_return.py` | ASKT, in an offscreen window | Yes |

**Breaks.** 52 single faults in `submit`, `take`, `submitToShiftEngine`, `goFromField`, `landSummon`, `searchTabsKey`, `dismiss`, `destination(for:)`, `open`, and the key and click wiring were built into a disposable worktree and switched on one at a time. Each made at least one test in the five suites fail. The same build with none switched on passed all 64.

**Not reached by XCTest.** The event that reports ⌘ released goes only through the app's event monitor. `field_keys.py` covers it. The click is delivered to the list on its own, which the address bar and the floating field both draw, because a hidden full window does not pass clicks on to it. The checks that keep a private tab out of a regular pair in `submit` and `take` have no test here, since the list never offers such a tab.

##### Current behavior worth knowing

These hold today and are now protected. Some may surprise whoever writes A02:

- In ⌘K, Return opens a tab outside the page's group, while ⌘Return and ⇧⌘Return open one inside it.
- An address typed in ⌘K is taken as its picked row. The tab therefore gets no typed address and no fallback to http, which the same address has in ⌘L and ⌘T.
- ⌘Return on an open tab in ⌘K goes to that tab. In the empty half of a pair it leaves the pair behind.
- ⌘Return in ⌘T opens in front, as Return does, and passes over the picked row, with a site in the field too since [D07](#d07-evidence) was fixed.
- A peek gets no typed address and no fallback to http from its field.

##### Results

- `rtk proxy python3 scripts/verify-search` passed 17 module tests and 96 XCTest cases. It now runs AddressSubmissionTests (37 cases), AddressSubmissionKeysTests (8), and SummonHeldTests, PeekAddressTests and EmptyHalfOpenTabsTests, which the map relies on.
- The five added suites take under 5 s of test time in all, so the hosted job's 20-minute timeout stays as it is.
- `shift_return.py`, `new_tab_in_group.py`, `newtab_floating_group.py`, `peek_cmd_l.py` and `field_keys.py` passed in a hidden debug build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The hosted job [has not run](#hosted-runner).
- A full SearchTests run in A00's groups had 17 failures. The five that fail alone are the same five. Eleven others were on A00's list and passed alone. The last, `ShortcutTests/testReboundArrowsMoveCaretInWebInputWithoutNavigating`, passed alone. Its group, which holds none of the suites changed here, failed again when repeated, so it depends on which older classes share a process. After that run only these tests changed, and the full run was not repeated.

**Rollback** — Revert the commit. No application code depends on it.

#### A01b-1 evidence

Recorded on 2026-12-22 on the application sources of `42ecd071`, with the [A00](#a00-evidence) host and toolchain. No application code changed.

**D02 is confirmed for every way of leaving it names, and D05 for tabs picked in ⌘K from an empty tab. D08a–D08f are new.** The space switch in D02 and the commands in D05 belong to A01b-2. No committed test asserts a defect. Each fix brings its own.

##### Leaving an empty tab that holds words

| Way of leaving | Words on return | |
| --- | --- | --- |
| Its row, ⌘1–9, previous or next tab, ⌃Tab, Previous Visited Tab | Back | |
| ⌘T, New Private Tab | Back | |
| Reopening tabs closed together, when the one that was in front returns there | Back | |
| `focusPane` to the other page of a pair | **Lost** | D02 |
| `open` in front, `arrive`, a bookmark's Open in Private Tab (`openShy`) | **Lost** | D02, which does not list `openShy` |
| `reopen` of one closed tab | **Lost** | D02 |
| A window opened by a page, at the end of the row or beside its page | **Lost.** Until another change clears it, the closed field still holds them over the new page. | D02 |
| New Tab in Group | **Lost** | D02, not listed there |
| Opening History, one of Search's own pages | **Lost** | D02, not listed there. The path belongs to A01b-2. |
| A bookmark or `visit` | The page replaces the empty tab and its words | D08f |
| A tile | Not reachable, because tiles hide once a word is typed. A pinned page's tile leaves the empty tab, any other fills it. | |
| A page opened behind | Never left. The words stay in the field. | |

Where the words are lost, words the tab kept from an earlier visit come back in their place.

D05: from an empty tab, a tab picked in ⌘K by Return, ⌘Return, a click or letting go of ⌘ leaves the search as that tab's draft. `submit` and `take` leave ⌘K before `select` decides what to keep. Over a page, picking a tab leaves nothing for ⌘T, which rules D05 out there.

##### Map

Callers found: rows, tab keys and the switcher through `select`; clicks and keys in a pair through `focusPane`; other applications' links through `arrive`; the bookmarks bar, menus and lists through `openBookmark` and `pickBookmark`; tiles through `openTile`; extensions through `visit`; ⇧⌘T and History through `reopen`; ⌘T, ⇧⌘N, menus and closing the last tab through `newTab`, `launchPrivate` and `addBlankPrivateTab`; WebKit through `createWebViewWith`. TDT is short for TabDraftTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `newTab`, `addBlankPrivateTab` → `holdsWords` | A tab with words is used again | NewTabAndEscapeTests, regular tab in front only | TDT `testATabHoldingWordsIsNotUsedAgain`, `testAnEmptyHalfIsNeitherUsedAgainNorClosed` | Yes |
| `beginPrivate` → `dropIdleBlanks` → `isIdleBlank` → `close` | A tab with a draft is closed | NewTabsPrivateTests, without a draft | TDT `testOnlyATabWithoutWordsMakesWayForAPrivateOne` | Yes |
| `launchPrivate` → `isIdleBlank` → `close` | The words go with the tab it replaces | NewTabsPrivateTests, words from ⌘L only | TDT `testAPrivateNewTabLosesNoWords` | Yes |
| `reopen(batch:)` → `close` | Undoing Clear closes a tab typed in since | None | TDT `testUndoingClearKeepsAnEmptyTabWithWords` | Yes |
| `activeID.didSet` → placeholder → delayed removal | The tab is removed with its words, or after it is in front again | LastTabNewTabTests | TDT `testThePlaceholder…`, `testAPageOpenedOverThePlaceholdersWordsLeavesItsTab` | Yes, apart from D08a |
| `select`, `keepDraft` → `Tab.draft` | Words move to another tab, or ⌘K's are kept | NewTabAndEscapeTests, LastTabNewTabTests in part | TDT `testWordsWaitInTheirTabAndComeBack`, `testEachEmptyTabKeepsItsOwnWords`, `testClosingTheTabInFrontLandsOnTheWaitingWords`, `testWordsGivenToTabSearchAreNotKept`, `testATabPickedOverAPageLeavesNoWords` | Yes, apart from D05 |
| `focusPane` | The arriving half loses its draft | None | TDT `testAnEmptyHalfGetsItsOwnWordsBack` | Yes, apart from D02 and D08c |
| `arrive`, `open`, `reopen`, `openShy` | An empty tab with words is replaced, or another tab's draft is lost | MarkdownRoutingTests, without words | TDT `testWaitingWordsOutlastWhateverOpensElsewhere`, `testAnotherAppsLinkTakesOnlyATabWithoutWords`, `testAPageOpenedInFrontTakesNoWordsAlong`, `testAPageOpenedBehindLeavesTheWordsInTheField` | Yes, apart from D02 |
| `createWebViewWith` → `activeID` | As above | PeekStackTests, for a peek | TDT `testAWindowOpenedByAPageLeavesTheOtherTabs` | Yes, apart from D02 |
| `openTile`, `openBookmark`, `visit` | The page opens in the wrong tab | HomeTilesTests and TilePinTests in part | TDT `testABookmarkOrTile…`, `testATileOfAPinnedPageLeavesTheEmptyTab` | Yes, apart from D08f |
| `typed` → `warmBlank` → `Tab.web` | A web view is made early, late or for another tab | None | TDT `testAnEmptyTabsPageIsMadeOnceAtTheFirstLetter`, `testWordsElsewhereMakeNoPageForAnEmptyTab` | Yes |
| `moveToWindow` → `receive` → `close` | The other window's words are closed (D08b) | None | None | Belongs to A01c with the other window moves |

**Breaks.** 40 single faults in the functions above were built into a disposable worktree and switched on one at a time. Each made at least one test in TabDraftTests fail. The same build with none switched on passed all 49 cases of TabDraftTests, NewTabAndEscapeTests, LastTabNewTabTests, NewTabsPrivateTests and TilePinTests.

**Not reached by XCTest.** The bookmark and tile paths read ⌘ from the current event, which a test cannot set, so the tests cover ⌘ through `pickBookmark(inNewTab:)` only. `dropIdleBlanks` also runs when ⇧⌘N brings back a closed window. That call is not tested, but the function is the one tested through `beginPrivate`.

##### Current behavior worth knowing

- Dismissing ⌘K on an empty tab leaves its words in the field, and they then become that tab's draft.
- Words typed in an empty tab before ⌘K go with ⌘K's. Picking a tab from its row afterwards forgets both.
- With New tabs are private on, ⌘T moves the words of the empty tab in front to the private tab and closes the empty one. If that tab was left and returned to before, its draft keeps it open and the words are in both.
- An empty tab closed by hand or by Clear takes its words with it, and ⇧⌘T does not bring it back.

##### Results

- `rtk proxy python3 scripts/verify-search` passed 17 module tests and 144 XCTest cases. It now runs TabDraftTests (26 cases), and NewTabAndEscapeTests, LastTabNewTabTests and NewTabsPrivateTests, which the map relies on. The four take under 2 s of test time in all.
- `new_tab_escape.py`, `new_tabs_private.py`, `close_blank_beside_pins.py`, `new_tab_grouped_blank.py`, `field_keys.py` and `home_tiles.py` passed in a hidden debug build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The hosted job [has not run](#hosted-runner).
- LastTabNewTabTests leaves tabs in the saved session. Two NewTabsPrivateTests cases fail after it in one process, with or without this change. `verify-search` gives each suite its own process.
- A full SearchTests run in A00's groups had 16 failures, 3,420 passes and 25 skips. The five that fail alone are the same five. Ten others were on A00's list and passed alone. The last, `TabJumpsBrowserTests/testPreviousVisitedTabWalksBackOneTabEachPress`, passed alone. Its new group holds only older classes and failed both times it was repeated, while the group it had before this suite was added passed.

**Rollback** — Revert the commit. No application code depends on it.

#### A01b-2 evidence

Recorded on 2026-12-22 on the application sources of `42ecd071`, with the [A00](#a00-evidence) host and toolchain. No application code changed.

**D01, the space switch in D02 and D06, and D05 for commands are confirmed. D09 is new.** On unchanged code:

| ID | Steps | Result today |
| --- | --- | --- |
| D01 | ⌘T over a private page, type words, Escape, go to a regular page, ⌘T | The words are in the field and are **sent to the suggestion provider** |
| D01 | The same, then ⌘T in another space, signed in separately | The same. Words typed over a regular page follow into the other space too. |
| D01 | The same with New tabs are private on, then New Tab in Group from a regular page | The same. ⌘T itself opens a private tab there. |
| D01 | ⌘T over a private page, type words, ⌘, for Settings, then ⌘T over a regular page | The same, because `show` calls `dismiss` |
| D02 | Type on an empty tab, switch space and return | The tab is there without its words |
| D02 | An empty tab with a draft is in front in the space being entered | Its field is empty. `enter` sets `typed` to nothing instead of the draft. |
| D02 | Type in ⌘T, switch space and return, ⌘T | The words are gone |
| D02 | Type on an empty tab, press ⌘, and return to the tab | The words are gone. `show` empties the field before `select` saves it. This way of leaving is not in D02's list. |
| D05 | ⌘T, then "settings", "history", "bookmarks", "passwords" or "downloads" by Return or a click, or `search://settings` by Return, then ⌘T | The command is back in the field |
| D05 | "new tab" or "new private tab" on an empty tab | The command stays as that tab's draft, so the tab counts as holding words |
| D06 | ⌘T, or New Tab in Group, then a space with an empty tab in front | The field is still ⌘T's. Return opens a second tab beside the empty one, and Open Blank Tab does nothing if the field was raised for a group. |
| D06 | ⌘K, then another space | ⌘K stays on. Over a page the field is closed and ⌃Tab is off. |
| D09 | Bookmark an address with a name and password, then type its host in the field | The row, and the field once the row is walked to, show the password |

"new tab" and "new private tab" typed over a page, and "toggle sidebar", leave no draft. ⌘K offers no commands.

None is recorded as expected behavior, and no committed test asserts them. Each fix brings its own test.

##### Map

Callers found: `dismiss` from Escape in App.swift, a click outside in Omnibox.swift, the address bar in AddressLine.swift, ⌘T and ⌘K pressed again, `show`, `bookmarkCurrent` and the test-only Bench commands. `enter` from `switchSpace`, which `addSpace` and `deleteSpace` call, from turning spaces off, and from OneWindow.swift and Twins.swift for merged and moved windows. `show` from the menus, commands, `open` and typed internal addresses. `bookmarkCurrent` from the menus, its key and the bookmark button. APT is short for AddressPrivacyTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `dismiss` → `launchDraft` → `launch` → `guess` | Private words appear in a regular field and are sent | None | APT `testWordsPutAwayComeBackOverTheSamePage`, `testWordsPutAwayWaitThroughAVisitToAnotherSpace`, `testWordsPutAwayStayInTheirWindow` | Yes, apart from D01 |
| ⌘T with New tabs are private → `launchPrivate` → a tab here or in the private window | Words are lost, stay behind or are sent | NewTabsPrivateTests for ⌘L here, `new_tabs_private.py` | APT `testWordsMoveToAPrivateTabWithoutBeingSent`, `testWordsMoveToThePrivateWindow` | Yes |
| `typed`, `siteChip` → `guess` → SuggestionSession, in private | Private text is sent | EngineSuggestTests for an empty private tab, `engine_suggestions.py` | APT `testNothingTypedInPrivateIsSent` | Yes |
| `guess` → `searchedBefore`, `recentPlaces`, `placeOffers` | A private field or another space shows history | EngineSuggestTests for a site in the field | APT `testAPrivateFieldOffersNoRecentPlacesOrPastSearches`, `testASeparateSpaceOffersOnlyItsOwnHistory`, `testPastSearchesDoNotFollowTheFieldToASeparateSpace` | Yes |
| `Spaces.enter` → `editing`, `typed`, `launching` | Words or an answer arrive in the next space, or a page is replaced | None | APT `testASpaceWith…`, `testAnAnswerStaysInTheSpaceItWasAskedFrom` | Yes, apart from D02 and D06 |
| `show(InternalPage)` → an empty tab, `dismiss`, `select` | Settings replaces a tab holding words or a private one, or opens in a private window | None | APT `testOnlyAnUnusedRegularTabBecomesSettings`, `testSettings…`, `testWordsInTheNewTabFieldWaitWhileSettingsOpens`, `testAPrivateWindowsSettingsOpenInARegularOne` | Yes, apart from D02 |
| Command → `newTabByHand`, `newShyTab`, `show` | A command from a private page opens a regular empty tab, or changes the page | AddressSubmissionTests for a regular page, `new_tabs_private.py` | APT `testCommandsRunFromAPrivatePage`, `testTheNewTabCommandIsPrivateWhenNewTabsAre` | Yes, apart from D05 |
| `bookmarkCurrent` → `launching`, `typed`, `launchDraft` | The wrong address is kept, or it stays as a draft | BookmarkFolderMemoryTests for ⌘T | APT `testOnlyAWebAddressInTheNewTabFieldIsBookmarked`, `testAnAddressOnAnEmptyTabIsNotBookmarked` | Yes |
| `addressForField` → ⌘L, `wordsToCarry` | A name and password are shown, or the page's address is taken for typed words | AddressLineLaunchTests, without a password | APT `testTheFieldNeverShowsANameOrPassword`, `testAPeeksNameAndPasswordAreNotShown` | Yes, apart from D09 |
| `copiedFieldAddress` | A name and password are copied, or ⌘T's own text is replaced | AddressLineLaunchTests, `international_address_field.py`, without a password | APT `testCopyingTheAddressLeavesOutTheNameAndPassword` | Yes |
| ⌘K → `openPages`, and a typed address → `askEngine` | A name and password are shown or sent | None | APT `testTabSearchDoesNotShowANameOrPassword`, `testAnAddressWithANameAndPasswordIsNotSent` | Yes |

**Breaks.** 47 single faults in the functions above, `History`'s choice by space, `Address.withoutCredentials` and the suggestion policy were built into a disposable worktree and switched on one at a time. 46 made at least one test in APT fail, and the same build with none switched on passed all 26. The one that passed left out `launchPrivate`'s copy of the words in `Tab.draft`. The field holds the same words, and `select` saves them on leaving, so nothing is lost today.

**Not reached by XCTest.** Escape, the click outside and ⌘C call these functions from the app's event monitor, a gesture and the field's editor. `new_tab_escape.py` and `field_keys.py` cover Escape. The click and ⌘C were read, not tested: a test of ⌘C would replace the clipboard of whoever runs it. Merged and moved windows call `enter` too and were also only read.

##### Current behavior worth knowing

- **A private field still offers rows from the space's regular history and bookmarks once words are typed**, along with their grey ending. Only recent places and past searches are withheld. Nothing is sent or remembered.
- With New tabs are private on, words left in ⌘T move to the private tab as ⌘L's and ⌘K's do. A question about them that is still waiting is dropped.
- Spaces that share sign-ins share one history, so its rows appear in each. Only a space signed in separately has its own.
- ⌘, pressed over words in ⌘T keeps them for the next ⌘T. The words of a command return the same way (D05), so that fix must tell the two apart.
- A site in the field stayed there through a switch between two spaces with empty tabs in front, though its past searches did not, until [D06](#d06-evidence) was fixed.
- ⇧⌘B keeps the name and password of an address, whether typed in ⌘T or in the page's own address. D09 is about showing them.
- ⌘L leaves out the name and password, so pressing Return on an unchanged address loads the page without them.

##### Results

- `rtk proxy python3 scripts/verify-search` passed 17 module tests and 144 XCTest cases. It now runs AddressPrivacyTests (26 cases, about 11 s, mostly waiting to see that nothing is sent), and BookmarkFolderMemoryTests, NewTabsPrivateTests and AddressLineLaunchTests, which the map relies on.
- `new_tabs_private.py`, `engine_suggestions.py`, `private_tab_window.py`, `command_bar.py`, `space_history.py`, `space_landing.py`, `site_search_suggestions.py`, `international_address_field.py`, `new_tab_escape.py` and `field_keys.py` passed in a hidden debug build. `new_tabs_private.py` confirms that ⌘L's words still move to a private tab in another window.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The hosted job [has not run](#hosted-runner).
- A full SearchTests run in A00's groups, while two other builds shared the Mac, had 23 failures. The five that fail alone are the same five. The other 18 passed alone: 11 are on A00's list, and ShortcutTests is on A01a's.
- Six were new: four in DownloadLifecycleTests and one each in NarrowColumnTests and SidebarSplitDragTests. With their groups repeated on a quieter Mac, only `SidebarSplitDragTests/testCarriedAlongTheColumnStillOpensAndReorders` failed again. Its group holds no suite changed here, so it depends on which older classes share a process. It was not repeated on `42ecd071`.
- After those runs only the new suite's cleanup of its second window changed. That suite, AddressSubmissionTests and BookmarkFolderMemoryTests passed again. The full run was not repeated.

**Rollback** — Revert the commit. No application code depends on it.

#### A01c evidence

Recorded on 2026-12-22 on the application sources of `42ecd071`, with the [A00](#a00-evidence) host and toolchain. No application code changed.

**The rest of D06 is confirmed, and D10 to D15 are new.** None is recorded as expected behavior, no committed test asserts them, and each fix brings its own test. The maintainer has not yet confirmed the new ones.

D06 beyond the space switch: ⌘K is up over a page or an empty tab, and a page comes in front without passing through `select`, `newTab` or `submit`. Reproduced with a link from another app (`arrive`), `open` in front, a bookmark, `visit`, a private tab opened on an address, and a closed tab reopened. `editing` becomes false and `summoning` stays true, so ⌃Tab goes to the next tab instead of raising the switcher. `select`, `newTab` and `focusPane` end it. Dismissing, ⌘W, ⌘K again, Return and a clicked row always ended it.

D10 depends on timing. In an offscreen window the first letter was lost in most tries when it came within 40 ms of the key, and never at 80 ms. In a hidden debug build, with keys posted to the app's own queue, it was lost in 2 of 8 tries with ⌘T and in none with ⌘L or ⌘K. An empty tab and an empty split page are not affected.

##### Map

Escape, ⌘W and Tab come from the window's key monitor in App.swift, ⌫ from the field's delegate, and ⌘W also from the menu. AET is short for AddressEscapeTests, AFT for AddressFocusTests, AXT for AddressExtensionPageTests, APT for AddressPlacesTests and AWT for AddressWindowsTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| Escape in `App.take` → direct writes, `dismiss`, `select`, `close` | Escape closes the wrong thing, or a tab with words | PeekAddressTests for one step over a peek, `escape_stops.py`, `new_tab_escape.py` | AET `testEscape…` | Yes |
| `closeFront` | ⌘W closes the page instead of the field | CloseKeysTests, `field_close.py` | AET `testCommandW…` | Yes |
| Tab → `lockSiteOffer`, ⌫ → no site | Words are lost, or the wrong site is searched | None for the keys | AET `testTabPuts…`, `testTheOtherTabs…`, `testTabSearchOffersNoSite`, `testDeleteTakes…` | Yes, apart from D14 |
| `launch`, `edit`, `summon`, `dismiss` → mode, words, rows | Another key's rows, words lost, or the field in the wrong place | `field_keys.py`, in part | APT `testEachKey…`, `testWordsGo…`, `testTheLastKey…`, `testOnlyThePageAddress…`, `testANewTabField…`, `testDismiss…` | Yes, apart from D11 |
| `focusRequest` → `focus` → `fieldFocused` | The keyboard has no target, or a letter replaces words | NewTabFieldFocusTests, `new_tab_focus.py` | AFT `testEveryWay…`, `testChangingTheKey…`, `testWhatIsSelected…` | Yes, apart from D10 |
| Key monitor → `holdKey` → `letGo` | First letters go to the page, are lost or arrive out of order | `field_keeps_keys.py` | AFT `testTheFirstLetters…`, `testAnEarlyReturn…`, `testOnlyTyping…`, `testKeysHeld…` | Yes, apart from D10 |
| `newTab`, `newTab(inGroup:)` → `coverExtensionNewTab`, page loaded → `watchOwnBox` | The field covers the page's own box, never comes, or closes under words | `newtab_extension_focus.py`, `newtab_extension_ownbox.py` | AXT, with a real extension | Yes |
| `startSplit`, `addPaneToSplit`, `focusPane` | The field is in the wrong half, or keeps its mode or words | EmptyHalfOpenTabsTests in part | APT `testASplit…`, `testAddingAPage…`, `testTheFieldGoesWithTheHalf…` | Yes |
| `followPeek`, `showPeek`, `closePeek`, `dismissPeek`, `keepPeek`, `openPeekMission` → `putAwayPeekField` | The peek's field edits the page after it, or another field closes | PeekAddressTests in part | APT `testTheFieldGoesWithItsPeek`, `testAPeekGone…`, `testLeavingAPeeksField…` | Yes, apart from D15 |
| `moveToWindow` → `detach`, `receive` | A field closes or keeps words in the wrong window | None | AWT `testAnEmptyTab…`, `testATabMoved…`, `testAPageMoved…`, `testATabArriving…` | Yes, apart from D12 and D13 |
| Move to Space → `finishMove` | The same, across spaces | None | AWT `testATabMovedToAnotherSpace` | Yes |
| `twinsChanged`, `takeLivePage` → `swap` | A change in one window closes the other's field | None | AWT `testTheSameTabs…`, `testAnEmptyTabsWords…`, `testAPageTaken…` | Yes |
| `Browsers.rehost` | Two browsers trading windows trade fields | None | AWT `testBrowsersTradingWindows…` | Yes |
| Any field operation → another window | Mode, words, rows, drafts or focus cross over | None | AWT `testNothingDone…`, `testTheNextNewTabField…`, `testKeysAct…`, `testAWalkEnds…`, AFT `testAHeldKey…` | Yes |

**Breaks.** 107 single faults in the paths above were built into a disposable worktree and switched on one at a time. **103 made at least one test in the five suites fail**, and the same build with none switched on passed. The first run found five gaps, in ⌘W after a walk, a draft emptied by Escape, one key pressed over another, a tab arriving over an empty one with words, and ⌘K's rows over an extension's page. The tests were strengthened and those faults then failed. Of the other four, two change nothing: `focus` selecting everything again, which AppKit has just done, and `holdKey` forgetting its request once it has expired. The last two are the two lines after a switch in `Spaces.enter`, which A01b-2 covers.

##### Order of steps

**Escape**, one step a press. The first that applies wins:

1. A tab being renamed or edited.
2. Over a peek: the picked row, then the field through `dismiss`, then the peek.
3. The new space card, What's New and the other panels, a message code, sign-in suggestions, the assistant, hiding, capture, review, a site's style and the find bar.
4. The picked row, unless it is ⌘T's default Open Blank Tab.
5. The floating sidebar.
6. On an empty tab, the site, the words and the draft together. ⌘K stays on.
7. The site tiles, if they have the keys. The press is left to them.
8. An empty tab without words, or an empty split page: `select` the tab looked at last, then `close`. Never the only tab.
9. The field over a page, through `dismiss`.
10. A loading page, if the setting asks for it. Otherwise the press is the page's.

**⌘W**: peeks laid out by Mission Control, ⌘T's field through `dismiss`, a field over a page, the peek, a panel, the picked tabs, the tab. The field goes whole, with its picked row and its site. Escape puts a panel away before the field, and ⌘W the field before a panel, although a comment in `closeFront` says they agree.

| Function | Order |
| --- | --- |
| `launch` | Private tab if new tabs are private. Window brought back. Put away if ⌘T is already up. `newTab` if the floating field is off, or over an empty tab, a peek or an extension's new tab page. Words taken from the field, or else the draft. Draft emptied. Bar, review and renaming ended. ⌘K off. Site removed. `editing`, `launching`, then the text, so that the rows are ⌘T's. Focus. |
| `edit` | Bar or floating field chosen. Put away if ⌘L is already up over a page. Words taken. ⌘K and ⌘T off. Peek chosen, only without words. Text. `editing`, `editingPeek`. Focus. |
| `summon` | Words taken. Review and renaming ended. ⌘T and the bar off. `summoning`, `summonHeld`, then the text, so that the rows are open tabs. `editing`. Focus. |
| `dismiss` | ⌘K and the walk off. ⌘T: words kept as the draft, everything closed. A site: removed, and stop. An empty split page: closed with its words. The bar over an empty tab: closed, emptied, and the tab's own field asked to take the keys. An empty tab: stop, words and rows left as they are (D11). A page: closed and emptied. |

##### Closed on an empty page

**The plan's note holds for what is drawn and not for what some actions do.** In an offscreen window, an empty split page and an empty tab reached by a space switch were drawn with `editing` true and then false, with the address bar on and off and the field centred or not. All eight pairs of pictures were identical, and so were `fieldShowing`, `fieldMode`, `fieldOnWindow`, `windowBlankID`, the rows and focus. Closing the field there changes these:

| Action | Today | Closed, as on any other empty tab |
| --- | --- | --- |
| Click the address bar | Nothing happens | The bar takes the field. Tried on a split page. |
| An address loaded into the tab from outside the field, such as by an extension or a coding agent | The empty field stays up over the page | The field goes. Tried by calling `go(to:)`. |
| ⇧⌘V while the field lacks the keys | Passed to whatever has them | Paste and Go. From reading `App.take` only. |

A click on the empty tab itself already does the same in both. With Double click to rename on, its delayed click is dropped today and would raise the field, from reading `clickedTabOnScreen`. Each change makes these tabs act as other empty tabs do, so Closed looks right for A03. The maintainer decides, and A03's PR states them.

##### Current behavior worth knowing

- ⌘K always has a row picked, so Escape takes two presses. ⌘W takes one.
- A site costs Escape a press in ⌘L and in `dismiss` on an empty split page. In ⌘T it goes with the field, and on an empty tab Escape clears it with the words.
- ⌘L and ⌘K keep the site of the field they replace, from reading. ⌘T removes it.
- Showing the field asks for the keys a second time, from `ContentView`'s `onChange(of: fieldShowing)`. Over a page the second request selects everything in the field again, which is D10.
- On an extension's new tab page, words carried from ⌘L or ⌘K are dropped.
- With the same tabs in every window, a page taken from under another window's field leaves that field up there, over the sleeping tab.

##### Results

- `rtk proxy python3 scripts/verify-search` passed 17 module tests and 166 XCTest cases. The five new suites add 70: AET 25, AFT 8, AXT 8, APT 16 and AWT 13. They take about 30 s, half of it in AXT, which waits for real pages, so the hosted job's 20-minute timeout stays as it is.
- `field_keys.py`, `field_close.py`, `field_keeps_keys.py`, `new_tab_focus.py`, `new_tab_escape.py`, `escape_stops.py`, `peek_cmd_l.py`, `newtab_extension_focus.py` and `newtab_extension_ownbox.py` passed in a hidden debug build. `field_window_keys.py` failed all 6 checks. It expects the field's editor to be an `NSTextView` by name, and it is now an `AddressEditor`. The field had the keys, so the script is out of date.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The hosted job [has not run](#hosted-runner).
- A full SearchTests run in A00's groups had 16 failures in 3,505 cases, all on A00's list. The five that fail alone are the same five, and the other 11 passed alone.

**Not covered.** The window in these tests is never in front, so no test shows AppKit handing a real key to it. The plan's manual checks after A05 and in A07 remain. To see D10 by hand, start `SEARCH_PROBE=address ./fresh.sh`, open a page, press ⌘T and type two letters as fast as you can, several times. Sometimes only the second letter is left.

**Rollback** — Revert the commit. No application code depends on it.

#### A01 merged

On 2026-12-23 the A01b-1, A01b-2 and A01c branches were merged into `develop` at `28cefc90`, after A01a. `verify-search` passed after each merge and ends with 17 module tests and 253 XCTest cases in 20 suites, about 71 s of test time. That is still well inside the hosted job's 20 minutes.

A full SearchTests run in A00's groups had 3,516 passes, 25 skips and 16 failures. The five that fail alone are the same five. The other 11 passed alone and were recorded before: ten in A00 or F00, and `TabJumpsBrowserTests/testPreviousVisitedTabWalksBackOneTabEachPress` in A01b-1.

#### D01 evidence

Fixed on 2026-12-23, on top of `63e8703d`, with the [A00](#a00-evidence) host and toolchain.

| | Before | After |
| --- | --- | --- |
| Words typed in ⌘T over a private page, put away, then ⌘T over a regular page | Restored, and sent to the suggestion provider | Not there. They wait for the next private field in that space. |
| ⌘T in another space | Any words restored and sent | Each space has its own draft |
| The window's only tab is private and moves to another window or space with words in the field | The words stay up over the regular tab left behind and can be sent, in every mode. Found while fixing D01. | The field closes and the words go. An empty tab takes its own along. |
| Regular words in the same space | Restored over any page | The same. Put away unchanged over a private page they stay regular. Changed there, they are private. |

NewTabDrafts holds the drafts by space and privacy. Browser takes from it in `launch` and `launchPrivate`, leaves words in it in `dismiss`, and clears the field when a private tab leaves the window without another to go to. A05 moves it into AddressSession.

##### Map

Callers of `launch`: ⌘T, + buttons, menus, New Tab in Group. Callers of `dismiss`: as in [A01b-2](#a01b-2-evidence). `activeID` becomes nil in `detach`, `finishMove` and Twins. All cases are in AddressPrivacyTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `dismiss` → `leave` → `launch` → `take` → `guess` | Private words appear over a regular page and are sent | `testWordsPutAwayComeBackOverTheSamePage` | `testD01PrivateWordsStayOutOfARegularPage`, `testD01PrivateWordsStayOutOfAGroupsNewTab` | Yes |
| The same, after `Spaces.enter` | Words follow into another space | `testWordsPutAwayWaitThroughAVisitToAnotherSpace` | `testD01WordsPutAwayStayInTheirSpace` | Yes |
| The same, regular words over a private page | Regular words are lost, or private changes to them return as regular | None | `testRegularWordsPutAwayComeBackOverAPrivatePage`, `testD01RegularWordsChangedInPrivateStayThere`, `testD01AnEmptyPrivateFieldHidesNoRegularWords` | Yes |
| `launchPrivate` → `take` → the private tab here or in the private window | Words are lost | `testWordsMoveToAPrivateTabWithoutBeingSent`, `testWordsMoveToThePrivateWindow` | `testPrivateWordsPutAwayMoveToAPrivateTab`, `testWordsPutAwayComeBackInThePrivateWindow` | Yes |
| `bookmarkCurrent` → `dismiss` | A kept address stays as a draft | `testOnlyAWebAddressInTheNewTabFieldIsBookmarked` | None needed | Yes |
| `detach`, `finishMove` → `activeID` nil → `clearField` | Private words outlast their page | None | `testD01PrivateWordsDoNotOutstayTheirPage`, `testD01PrivateWordsLeaveWithTheirEmptyTab` | Yes |

**Breaks.** 17 single faults were built into a disposable worktree and switched on one at a time. Each made at least one test fail, and the build with none switched on passed.

##### Left as it is

- Private words cleared by a moved page are not kept as a draft, as when another tab is selected (D08e). The regular case of the same move is D13 and unchanged.
- A regular draft raised over a private page, handed to ⌘L and back to ⌘T, then put away, counts as private. It errs on the private side.
- With New tabs are private on, ⌘T still moves a regular draft to the private tab.

##### Results

- The gap tests passed on unchanged code and were committed first. Each defect test failed before its part of the fix, except `testD01AnEmptyPrivateFieldHidesNoRegularWords`, which guards the fix itself and was shown to fail by a break.
- `rtk proxy python3 scripts/verify-search` passed 17 module tests and 263 XCTest cases. The new cases are in AddressPrivacyTests (now 36), which it already ran, so `SUITES` is unchanged.
- `new_tabs_private.py`, `engine_suggestions.py`, `private_tab_window.py`, `command_bar.py`, `space_history.py`, `space_landing.py`, `new_tab_escape.py`, `field_keys.py`, `new_tab_in_group.py` and `newtab_floating_group.py` passed in a hidden debug build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The hosted job [has not run](#hosted-runner).
- A full SearchTests run in A00's groups, beside `verify-search` and the scenarios, had 3,524 passes, 25 skips and 18 failures. The five that fail alone are the same five, and ten others are in the [merged A01 record](#a01-merged). `DownloadLifecycleTests/testARefusedDownloadsFolderAsksOnceAndKeepsThePick`, also in that record, failed again alone during that run. Two GroupPeekTests cases were new. On a quieter Mac all three passed alone and with their groups.

**Rollback** — Revert the fix. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D02 evidence

Fixed on 2026-12-23, on top of `44b8eead`, with the [A00](#a00-evidence) host and toolchain.

| | Before | After |
| --- | --- | --- |
| Words in an empty tab, then the other half of its pair, a page opened in front, another app's link, Open in Private Tab, ⇧⌘T, New Tab in Group, a window opened by a page, ⌘, or another space | Gone on return, or older words in their place | Back on return |
| A window opened by a page | The closed field still holds the words over the new page | The field is empty |
| Going to a space with an empty tab in front | Its field is empty, whatever was left in it | It shows its own words |
| Words in ⌘T over a page, then another space | Gone | They wait for the next ⌘T in the space left, private ones for a private page |
| Words given to ⌘K, or sent with ⇧⌘Return from an empty tab | Not kept | The same |

Every path calls `keepDraft` before another tab takes the front, as `select` did. `Spaces.enter` calls `keepWordsLeavingSpace` before the space or tab changes, so the words are filed under the place they were typed in.

##### Map

Callers: those in [A01b-1](#a01b-1-evidence) and, for `enter` and `show`, [A01b-2](#a01b-2-evidence). `open` also serves an extension's new tab page and Open All in Tab Group. `focusPane` also serves New Split and Add Page to Split View. TDT is TabDraftTests, APT is AddressPrivacyTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `focusPane` → `keepDraft`, the half's own draft | A half loses its words, or gets the other's | TDT `testAnEmptyHalfGetsItsOwnWordsBack` | TDT `testD02EachHalfOfAPairKeepsItsWords` | Yes |
| `open` in front, `arrive`, `addPrivateTab`, `reopen`, `newTab(inGroup:)` → `keepDraft` | Words are lost, or older ones return | TDT `testAPageOpenedInFrontTakesNoWordsAlong` | TDT `testD02WordsOutlastWhateverOpensInFront`, `testAPageOpenedInFrontPutsTheFieldAway` | Yes |
| `createWebViewWith`, at the end or beside its page | Words are lost, or stay over the page | TDT `testAWindowOpenedByAPageLeavesTheOtherTabs` | TDT `testD02WordsOutlastAWindowOpenedByAPage` | Yes |
| `show` → `select` → `keepDraft` | The field is cleared before the words are kept | APT `testSettingsLeavesTheWordsOfTabsBehind` | TDT `testD02WordsOutlastWhateverOpensInFront` | Yes |
| `enter` → `keepDraft`, then the arriving tab's draft → `guess` | Words are lost, follow into the next space, or private ones are sent | APT `testASpaceWithAnEmptyTabArrivesReadyToType` | APT `testD02AnEmptyTabsWordsWaitThroughASwitchOfSpace` | Yes |
| `enter` with ⌘T up → `NewTabDrafts.leave` | Words are lost, or private ones return as regular | APT `testASpaceWithAPageArrivesWithTheFieldAway` | APT `testD02NewTabWordsWaitThroughASwitchOfSpace`, `testASpacesNewTabWordsOutlastAVisitWithTheFieldUp` | Yes, apart from the last, which guards against a loss in the state D06 leaves |
| Each of these with ⌘K up | A tab search is kept as a draft | TDT `testWordsGivenToTabSearchAreNotKept` | TDT `testTabSearchsWordsAreNotKeptWhateverOpens`, `testTabSearchsWordsAreNotKeptInAnEmptyHalf`, APT `testOnlyNewTabWordsWaitThroughASwitchOfSpace` | Yes |
| ⇧⌘Return → `goFromField` → `open` | Words already used stay as a draft | None | TDT `testWordsThatOpenedAPageAreNotKept` | Yes |

**Breaks.** 18 single faults were built into a disposable worktree and switched on one at a time. 17 made at least one test in TDT or APT fail, and the build with none switched on passed. The other left a field raised over a page up when another page opened in front. `testAPageOpenedInFrontPutsTheFieldAway` was added for it and fails with that break.

##### Left as it is

- After a space switch with ⌘T or ⌘K up, an empty tab in front still shows that mode (D06), now with the tab's own words in the field. While it does, putting ⌘T away files those words as the space's new tab draft, and changes made under ⌘K are not kept. Read, not tested. The tab's words were lost on this path before too. The [D06 fix](#d06-evidence) ended both.
- A bookmark still takes an empty tab with words (D08f). ⌘T's words are still lost when another tab or a link comes in front in the same space (D08e).
- Opening a window or page over ⌘K left ⌘K on until [D06](#d06-evidence) was fixed.

##### Results

- The gap tests passed on unchanged code and were committed first, apart from `testAPageOpenedInFrontPutsTheFieldAway`, which was written after the fix and not run on the old code. Each `testD02…` test failed before the fix.
- TabDraftTests (33), AddressPrivacyTests (40), NewTabAndEscapeTests, LastTabNewTabTests, NewTabsPrivateTests, AddressSubmissionTests, AddressSubmissionKeysTests, AddressPlacesTests, AddressEscapeTests, AddressWindowsTests, AddressLineLaunchTests, EmptyHalfOpenTabsTests, PeekAddressTests, PeekStackTests, SplitManyTests and ReopenHistoryTests passed. No suite was added, so `SUITES` is unchanged.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed without a change to the baseline.
- `Tests/*.py` scenarios and the full SearchTests run were not run for this fix alone.

**Rollback** — Revert the fix. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D03 evidence

Fixed on 2026-12-23, on top of `44b8eead`, with the [A00](#a00-evidence) host and toolchain.

| Over a peek | Before | After |
| --- | --- | --- |
| ⌘L, then click a row | The page under the peek went there | The peek goes there |
| ⌘L, then ⇧Return with an engine set for it | The page under the peek showed the search | The peek shows it |
| Words typed in ⌘K, or in ⌘T before the peek came up, then ⌘L and Return, ⇧Return, a click or Paste and Go | The page under the peek went there | The peek goes there |
| The same carried words, then the peek closes | The field stayed up, for the page under it | The field and its words go with the peek, as when they are typed after ⌘L |
| The same carried words, then ⌘K or ⌘C | Compared with the address of the page under the peek | Compared with the peek's address |

`edit` marks the field as the peek's whether or not it carries words over. `take` and `submitToShiftEngine` send their address to `pageOfField`: the peek the field was raised over, or else the tab in front. ⌘T, ⌘K, ⌘Return, commands and open tabs keep their destinations.

##### Map

Callers of `take`: a click on a row in the field's list. Of `submitToShiftEngine`: ⇧Return and ⇧Enter in the app's key handler. Of `edit`: ⌘L, Open Address…, a click in the address bar and the bench. `editingPeek` is read by `wordsToCarry`, `copiedFieldAddress`, `goFromField`, `putAwayPeekField` and `pageOfField`, and cleared when `editing` ends. AST is short for AddressSubmissionTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| Click → `take` → `pageOfField` | The page under the peek is replaced | AST `testAPlaceClickedGoesWhereReturnTakesIt`, without a peek | AST `testD03AClickedRowChangesThePeek` | Yes |
| ⇧Return → `submitToShiftEngine` → `pageOfField` | As above, or ⌘K's search replaces the peek | AST `testShiftReturn…`, without a peek | AST `testD03ShiftReturnChangesThePeek`, `testShiftReturnInTabSearchLeavesThePeek` | Yes |
| ⌘K or ⌘T → `edit` with words → `submit`, `submit(address:)`, `submitToShiftEngine`, `take` | The page under the peek is replaced, or a hidden peek is | PeekAddressTests `testAHiddenPeekDoesNotTakeTheField`, without words | AST `testD03WordsCarriedToThePeeksFieldChangeThePeek`, `testWordsCarriedOverAnotherTabLeaveTheHiddenPeek` | Yes |
| `edit` again → `putAway` | The field stays up, or a page changes | PeekAddressTests `testCommandLAgainPutsTheFieldAwayAndLeavesThePeek`, without words | AST `testCommandLAgainPutsCarriedWordsAwayOverAPeek` | Yes |
| `closePeek`, `dismissPeek` → `putAwayPeekField` | The words are left up for the page under the peek | PeekAddressTests `testTheFieldGoesWhenThePeekCloses`, without words | AST `testD03TheFieldWithCarriedWordsGoesWithThePeek` | Yes |
| ⌘K → `wordsToCarry` | Typed words are taken for the page's own address and dropped | None over a peek | AST `testD03ThePagesAddressTypedOverAPeekIsCarriedBack` | Yes |
| ⌘C → `copiedFieldAddress` | Another page's address is copied | AddressLineLaunchTests, without a peek | AST `testD03CopyInThePeeksFieldKnowsThePeek` | Yes |
| Command or open tab → `take`, `submit` | The peek or the page under it changes | AST `testACommandClickedLeavesThePage`, `testAnOpenTabPickedIsGoneTo`, without a peek | AST `testOtherChoicesOverAPeekLeaveBothPages` | Not broken on purpose: this change leaves those branches alone |

**Breaks.** 10 single faults were built into a disposable worktree and switched on one at a time. Each made at least one test in AST or PeekAddressTests fail, and the build with none switched on passed all 59.

##### Left as it is

- ⇧Return in ⌘K over a peek replaced the page under it until [D04](#d04-evidence) was fixed.
- ⌘K raised out of the peek's field still closes with the peek (D15). That now includes ⌘K, words, ⌘L, ⌘K, because ⌘L makes the field the peek's. Before, it stayed up.
- A peek without an address yet still leaves ⌘L to the page under it.
- An address typed for a peek is still not remembered as typed, as in [A01a](#a01a-evidence).

##### Results

- The four gap tests passed on unchanged code and were committed first. The six `testD03…` cases failed before the fix and pass after it. The ⌘C case first failed on a fixture address that is shown as it is written. With that corrected, its failure without the fix comes from break 1.
- AddressSubmissionTests (47, was 37), PeekAddressTests (12), AddressSubmissionKeysTests (8), AddressLineLaunchTests (9), FloatingAddressCommandTests (2), PeekStackTests (5), AddressEscapeTests (25) and AddressPrivacyTests (36) passed. The new cases are in a suite `verify-search` already runs, so `SUITES` is unchanged.
- SwiftFormat and strict SwiftLint passed on both changed files.

**Rollback** — Revert the fix. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D05 evidence

Fixed on 2026-12-23, on top of `44b8eead`, with the [A00](#a00-evidence) host and toolchain.

| | Before | After |
| --- | --- | --- |
| A tab picked in ⌘K from an empty tab, by Return, ⌘Return, a click or letting go of ⌘ | The search is that tab's draft | No draft, not even one it kept from an earlier visit |
| A command, or a page's address such as `search://settings`, in ⌘T | Back in the field at the next ⌘T, if it opened one of Search's own pages | Nothing there |
| "new tab" or "new private tab" on an empty tab | The command is that tab's draft, so the tab counts as holding words | No draft |
| The menu's New Tab run from the list on an empty tab, with New tabs are private on | The command moves to the private tab | It opens empty |
| A page's address typed in the private window, where the page opens in a regular one | The address stays in the field | The field closes, or is empty on an empty tab |
| A tab picked in ⌘K from the [placeholder](#a01b-1-evidence) left by the last closed tab | The placeholder stays, holding the search | It goes, as when nothing was typed |

`submit` and `take` do what the words ask for inside `spendingWords`. The words stay in the field until the tab or page is open, because `newTab`, `addBlankPrivateTab` and `show` go by whether the empty tab in front holds any. Whatever keeps a draft reads `wordsToKeep`, which is empty meanwhile. `show` cannot tell a command from ⌘, so the distinction is made before it. A05 moves this into AddressSession.

##### Map

Callers of `submit`: Return, ⌘Return, ⇧⌘Return and `landSummon`. Callers of `take`: a click in the list. APT is AddressPrivacyTests and TDT is TabDraftTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `submit`, `take`, `landSummon` → `select` → `Tab.draft` | The search returns as a draft, or an older draft does | TDT `testATabPickedOverAPageLeavesNoWords`, over a page | TDT `testATabPickedFromAnEmptyTabLeavesItEmpty`, `testD05ATabPickedInTabSearchLeavesNoDraft` | Yes |
| The same → `activeID.didSet` → placeholder | An empty tab with no row stays | TDT `testThePlaceholder…` | TDT `testD05ThePlaceholderDoesNotStayForWordsUsedInTabSearch` | Yes |
| `submit`, `take` → command → `show`, `newTab`, `newShyTab` | The page or tab takes the empty tab's place | APT `testCommandsRunFromAPrivatePage` | APT `testACommandTypedOnAnEmptyTabLeavesTheTab`, `testACommandTypedInTheNewTabFieldLeavesThePage` | Yes |
| The same → `keepDraft` → `Tab.draft` | The command returns as a tab draft | None | APT `testD05ACommandIsNoTabDraft` | Yes |
| The same → `dismiss` → NewTabDrafts | The command returns as a new tab draft | None | APT `testD05ACommandIsNoNewTabDraft` | Yes |
| The same → `launchPrivate` → `wordsToCarry` | The command moves to a private tab | None | APT `testD05TheMenusNewTabCarriesNoCommandAlong` | Yes |
| `submit` → `show` in another window | The address stays in this one | APT `testAPrivateWindowsSettingsOpenInARegularOne`, for ⌘, | APT `testD05APagesAddressDoesNotStayInThePrivateWindow` | Yes |
| ⌘, → `show` → `dismiss` | Words that were no command are lost | APT `testWordsInTheNewTabFieldWaitWhileSettingsOpens` | None needed | Yes |

**Breaks.** 17 single faults were built into a disposable worktree and switched on one at a time. Each made at least one test in TDT or APT fail, and the build with none switched on passed all 71.

##### Left as it is

- A tab picked by its row while ⌘K is up does not pass through `submit` or `take`. ⌘K's words are not kept, but a draft from an earlier visit to the empty tab is. Read, not tested.
- ⌘Return in ⌘T passes over the rows, so "settings" is searched for there.

##### Results

- The gap tests passed on unchanged code and were committed first. All six D05 tests failed before the fix and pass after it.
- TabDraftTests (29), AddressPrivacyTests (42), NewTabAndEscapeTests, LastTabNewTabTests, NewTabsPrivateTests, AddressSubmissionTests, AddressSubmissionKeysTests, SummonHeldTests, AddressCommandTests, AddressEscapeTests, AddressPlacesTests, AddressWindowsTests and EmptyHalfOpenTabsTests passed: 203 cases, each suite in its own process.
- The new cases are in suites that `verify-search` already runs, so `SUITES` is unchanged.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed. `verify-search` as a whole, the scenarios and a full SearchTests run were not run for this change alone.

**Rollback** — Revert the fix. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D07 evidence

Fixed on 2026-12-23, on top of `44b8eead`, with the [A00](#a00-evidence) host and toolchain.

| | Before | After |
| --- | --- | --- |
| ⌘Return in ⌘T with a site in the field | The tab opens behind, in the page's group | It opens in front, in no group, as without a site |
| The same in a field raised by New Tab in Group | Behind, in the page's group | In front, at the end of the group the field was raised for |
| The same with a row walked to | The row opens | The row is passed over and the site is searched for the words in the field, as without a site |
| The same with an address after the site | Searched for on the site, but the tab kept the search as an address typed | Searched for on the site. No typed address and no guess is kept. |

`submit(aside:front:)` takes ⌘T's ⌘Return path with a site too, and that path treats what follows a site as words. Nothing else changed.

##### Map

⌘Return and ⇧⌘Return reach `submit(aside:front:)` from the window's key monitor in App.swift. No other caller passes `aside`. AST is short for AddressSubmissionTests, which holds every case below.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| ⌘T, site, ⌘Return → `goFromField` → `open(loose:)` | The tab opens behind or in the page's group | None with a site. `testFromTheFloatingNewTab` without. | `testD07CommandReturnWithASiteOpensInFrontInNoGroup` | Yes |
| The same → `launchGroup` → `open` | The tab misses the group the field was raised for | `testTheGroupTheFieldWasRaisedForGetsTheTab`, without a site | `testD07TheGroupTheFieldWasRaisedForGetsTheSitesTab` | Yes |
| The same → `destination(for:)` → `typedAddress`, `dnsRetry`, `httpsGuess` | The address opens instead of being searched for, or is remembered | None | `testD07AnAddressAfterASiteIsSearchedForThere` | Yes |
| The same with a picked row | A row opens in place of the words | None | `testD07CommandReturnWithASitePassesOverThePickedRow` | Yes |
| ⌘L or ⌘K, site, ⌘Return, and ⇧⌘Return in ⌘L or ⌘T | The tab changes place | `testTheSiteInTheFieldGetsTheWords`, Return in ⌘L only | `testTheSiteInTheFieldGetsTheWordsInATabOfTheirOwn` | Yes |
| A site with nothing typed | A tab opens, or nothing says it was refused | `testNothingTypedIsRefused`, without a site | `testASiteWithNothingTypedIsRefused` | Yes |

**Breaks.** 10 single faults in `submit` and `open` were built into a disposable worktree and switched on one at a time. Each made at least one test in AddressSubmissionTests fail, and the build with none switched on passed all 51 cases of that suite and AddressSubmissionKeysTests.

##### Left as it is

- ⇧⌘Return in ⌘T with a site still opens in front in the page's group, and takes a picked row. Without a site it opens in no group, so the two still differ. D07 names only ⌘Return. For the maintainer to decide. If it should match, drop `|| !front` from the condition and move ⇧⌘Return's case in `testTheSiteInTheFieldGetsTheWordsInATabOfTheirOwn` to the D07 test.
- With a site in the field, Return and ⌘L's ⌘Return still keep the site's search as an address typed when the words look like an address. Read in `submit`, and seen for ⌘T's ⌘Return before the fix. They keep no guess.

##### Results

- The gap tests passed on unchanged code and were committed first. Three of the four defect tests failed before the fix for the reason they name. `testD07CommandReturnWithASitePassesOverThePickedRow` first failed in its own setup, which was then corrected. Break 1, which restores the old condition, shows that it fails without the fix.
- AddressSubmissionTests (43 cases), AddressSubmissionKeysTests (8) and AddressPrivacyTests (36) passed. `verify-search` already runs all three, so `SUITES` is unchanged.
- SwiftFormat and strict SwiftLint passed on both changed files.
- Not run on this branch: the full `verify-search`, the full SearchTests, scenarios in a hidden debug build, and dependency boundaries.

**Rollback** — Revert the fix. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D02, D03, D05 and D07 merged

The four fixes were made in parallel on `44b8eead` and merged on 2026-12-23. Merging changed two things:

- `keepWordsLeavingSpace` (D02) reads `wordsToKeep` (D05), so a command that changes space leaves no draft.
- A command such as Next Tab that goes to an empty tab emptied the field afterwards, and with it that tab's draft. `spendingWords` now returns the words waiting there. APT `testACommandLeavesTheWordsWaitingInTheTabItGoesTo` failed before this, and `testACommandOnAnEmptyTabBringsBackNoOlderWords` guards the other side.

Results on the merged code:

- Every suite of `verify-search` passed with its 17 module tests, each suite in its own process and five at a time instead of through the script. With PeekStackTests, AddressCommandTests, FloatingAddressCommandTests, SplitManyTests and ReopenHistoryTests that is 332 XCTest cases. `SUITES` is unchanged.
- `split_view.py`, `site_search.py`, `peek_stays.py`, `engine_suggestions.py`, `shift_return.py`, `field_keys.py`, `new_tab_escape.py`, `command_bar.py`, `site_search_suggestions.py`, `space_landing.py`, `space_history.py`, `newtab_floating_group.py`, `new_tab_in_group.py`, `new_tabs_private.py`, `private_tab_window.py`, `peek_cmd_l.py`, `new_tab_grouped_blank.py`, `home_tiles.py` and `close_blank_beside_pins.py` passed in a hidden debug build. Only a private function was renamed after that build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The full SearchTests run was left out at the maintainer's request.

**Rollback** — D03 and D07 can each be reverted alone. Revert the merge fix, then D05, before D02.

#### D06 evidence

Fixed on 2026-12-23, on top of `5a886e6e`, with the [A00](#a00-evidence) host and toolchain.

| | Before | After |
| --- | --- | --- |
| ⌘T or ⌘K up, then a space with an empty tab in front | The field is still ⌘T's or ⌘K's. Return opens a second tab. | It is the empty tab's own field, with its own words and rows. Return fills the tab. |
| The same, then Escape or another tab | The tab's words become ⌘T's draft, or changes to them are lost | They stay the tab's |
| New Tab in Group, then another space | The group comes along, and Open Blank Tab does nothing | It is left behind |
| A site in the field of an empty tab, then a space with another | The site comes along | It goes with the field. The words wait in their tab. |
| ⌘K up, then a link from another app, a page or private tab in front, a bookmark, ⇧⌘T or a window opened by a page | ⌘K stays on with no field, and ⌃Tab brings no switcher up | ⌘K ends with its field |
| The same after a walk with ⌘ held | Letting go of ⌘ leaves the page just opened for the row picked. Found while fixing D06. | Nothing happens |

`editing` ends ⌘K when it becomes false, as it did ⌘T. `showFieldOnArrival` closes the field before showing the arriving tab's.

##### Map

Callers of `enter`: space buttons, menus, keys, swipes and `addSpace` through `switchSpace`, a merged window, and tabs moved with their space followed. `summoning` is read by `allowsTabSwitcher`, `fieldMode`, `keepDraft`, the rows, and both `submit` functions. Every function that closes the field keeps an empty tab's words first, so ending ⌘K there keeps none of its words. APT is AddressPrivacyTests, PLT is AddressPlacesTests and TDT is TabDraftTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `enter` → `showFieldOnArrival` → `fieldMode`, `submit` | Return opens a tab beside the empty one | APT `testASpaceWithAnEmptyTabArrivesReadyToType`, from ⌘L | APT `testD06ASwitchOfSpaceClosesTheField` | Yes |
| The same → `dismiss`, `keepDraft` | The tab's words are filed as ⌘T's, or lost | None | APT `testD06AnArrivingTabsWordsStayItsOwn` | Yes |
| The same → `launchGroup` → `openBlankTabFromMenu` | A tab is made for another space's group, or none | None | APT `testD06TheGroupIsLeftBehindOnASwitchOfSpace` | Yes |
| The same → `siteChip` | Words are searched for on a site picked elsewhere | None | APT `testD06ASwitchOfSpaceLeavesTheSiteBehind` | Yes |
| `enter` → `keepWordsLeavingSpace`, before closing | ⌘T's words are lost, or ⌘K's kept | APT `testD02NewTabWordsWaitThroughASwitchOfSpace`, `testOnlyNewTabWordsWaitThroughASwitchOfSpace` | None needed | Yes |
| `arrive`, `open`, `openBookmark`, `visit`, `openShy`, `reopen` → `editing` → `allowsTabSwitcher`, `landSummon` | ⌃Tab is off, or ⌘ let go of leaves the page | PLT `testTheTabSwitcherIsBackOnceTabSearchIsPutAway`, its own ways only | PLT `testD06TabSearchEndsWhenAPageComesInFront` | Yes |
| `createWebViewWith` → the same | As above | None | TDT `testD06TabSearchEndsWhenAPageOpensAWindow` | Yes |
| `open` behind | ⌘K ends while its field is up | None | PLT `testTabSearchStaysUpWhileAPageOpensBehind` | Yes |

**Breaks.** 11 single faults were built into a disposable worktree and switched on one at a time. Each made at least one test in the three suites fail, and the build with none switched on passed.

##### Left as it is

- With profiles merged into one window, going to another profile's space brings that profile's own window up instead of calling `enter`. The window left keeps its field for when it comes back. Read, not tested.
- A window's only tab moved away still leaves the field up over the empty tab in its place (D13).
- ⌘K pressed twice on an empty tab still leaves its rows (D11).
- ⌘T's words are still lost when a tab or link comes in front in the same space (D08e).

##### Results

- The guard test passed on unchanged code and was committed first. Each of the six `testD06…` tests failed before the fix.
- Every XCTest suite of `verify-search` passed, each in its own process and five at a time instead of through the script. With PeekStackTests, AddressCommandTests, FloatingAddressCommandTests, SplitManyTests, ReopenHistoryTests, TabSwitcherTests, SnappySpacesTests, SpaceRoutesTests, MarkdownRoutingTests, OneWindowTests and MoveToSpaceFollowsTests that is 374 cases. The new cases are in suites it already runs, so `SUITES` is unchanged.
- `engine_suggestions.py`, `new_tabs_private.py`, `field_keys.py`, `newtab_floating_group.py`, `new_tab_in_group.py`, `site_search.py`, `space_landing.py`, `space_history.py`, `site_search_suggestions.py`, `private_tab_window.py`, `new_tab_escape.py`, `command_bar.py`, `tab_switcher.py`, `peek_cmd_l.py`, `new_tab_grouped_blank.py` and `home_tiles.py` passed in a hidden debug build.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed. The full SearchTests run and the 17 module tests, whose target is unchanged, were not run.

**Rollback** — Revert the fix. The guard test, in its own commit before it, passes either way. No saved data changes.

#### D04 evidence

Fixed on 2026-12-23, on top of `1e47874a`, with the [A00](#a00-evidence) host and toolchain. This was the last confirmed defect before A02.

| ⇧Return, with an engine set for it | Before | After |
| --- | --- | --- |
| ⌘K over a page, words typed there or brought from ⌘T or ⌘L | The page is replaced by the search | The search opens in a tab in front, in no group, as Return's does |
| ⌘K over a peek | The page under the peek is replaced | The same new tab. The peek and the page under it stay. |
| ⌘K on an empty tab, ⌘L, ⌘T, an empty tab, a peek's own field | Where Return would go | The same |

`submitToShiftEngine` now asks what `submit` asks: whether ⌘K is up over a page. What is sent, and to which engine, is unchanged.

##### Map

Its one caller is ⇧Return or ⇧Enter in the app's key handler, and only with an engine chosen. The launcher has a function of its own by that name, which this does not touch. AST is AddressSubmissionTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| ⌘K over a page → `submitToShiftEngine` → `open(loose:)` | The page is replaced, or the tab opens behind or in its group | None | AST `testD04ShiftReturnInTabSearchOpensATab`, `shift_return.py` | Yes |
| The same over a peek | The peek or the page under it is replaced | AST `testShiftReturnInTabSearchLeavesThePeek`, for the peek | AST `testD04ShiftReturnInTabSearchOverAPeekOpensATab`, beside Return | Yes |
| ⌘K, ⌘L, ⌘T, an empty tab → the same | The search goes elsewhere | AST `testShiftReturnSearchesItsEngineWhereReturnWouldGo`, `testD03ShiftReturnChangesThePeek`, `testTheGroupTheFieldWasRaisedForGetsTheTab` | None needed | Yes |
| ⌘K with nothing typed | A tab opens, or the field goes | AST `testShiftReturnWithNothingTypedIsRefused`, ⌘L and ⌘T only | AST `testShiftReturnInTabSearchWithNothingTypedIsRefused` | Yes |
| No engine chosen | The key is taken from Return | AST `testShiftReturnWithNoEngineIsLeftToReturn`, `shift_return.py` | None needed | Yes |

**Breaks.** 9 single faults were built into a disposable worktree and switched on one at a time. Each made at least one test in AST fail, and the build with none switched on passed.

##### Left as it is

- ⇧Return passes over the picked row, so in ⌘K it searches for the words where Return would go to the tab picked. That is what the setting promises.
- With nothing typed, ⇧Return in ⌘K is refused and the field stays, where Return with nothing picked closes it.

##### Results

- The guard test passed on unchanged code and was committed first. Both `testD04…` tests failed before the fix, in their ⇧Return cases only.
- Every XCTest suite of `verify-search` passed, each in its own process and five at a time instead of through the script. With PeekStackTests, AddressCommandTests, FloatingAddressCommandTests, TabSwitcherTests and SiteSearchTests that is 334 cases. The new cases are in a suite it already runs, so `SUITES` is unchanged.
- `shift_return.py`, which now presses ⇧Return in ⌘K, `field_keys.py`, `engine_suggestions.py`, `site_search.py`, `command_bar.py`, `tab_switcher.py`, `peek_cmd_l.py` and `newtab_floating_group.py` passed in a hidden debug build.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed. The full SearchTests run and the 17 module tests, whose target is unchanged, were not run.

**Rollback** — Revert the fix. The guard test, in its own commit before it, passes either way. No saved data changes.

#### Full run before A02

On 2026-12-23 a full SearchTests run in A00's groups on `49d693ae`, with every confirmed defect fixed, had 3,563 passes, 25 skips and 29 failures:

- The five that fail alone are the same five, and ten others are in the [merged A01 record](#a01-merged) and passed alone.
- Two NewTabFieldFocusTests cases were new and failed alone. They type a letter in an empty tab, visit another space and expect the field to be empty on return, which is the loss [D02](#d02-evidence) fixed. The helper that types the letter now clears it. No assertion changed, and the suite passed (14 cases). The runs for D02 and D06 did not include it, so `verify-search` now does.
- All 12 NotificationTabTests cases were new and passed alone. ArcToolbarTests leaves a window on screen, which their teardown reports. FeedbackTests, added in `d1500136`, moved the two into one group. The same group fails the same way on `d1500136`, before these fixes. Neither suite was changed.

The full run was not repeated after the change to the test helper.

### A02 · Return a decision

**Depends on** — A01 and every confirmed fix.

**Protect first** — Trace both `submit` functions, `submitToShiftEngine`, `take`, `goFromField` and everything they call in the window. Cover every branch in each mode, including the group, foreground state, typed address facts, and the drafts left behind.

**Change** — Extract a value-based decision for Return, ⌘Return, ⇧⌘Return, ⇧Return and a clicked row. Browser supplies the facts, carries out the result and clears the field as each path does today. Give `destination(for:)` its site argument. Correct the architecture map, which assigns the execution of address commands to AddressSession.

**Verify and accept** — Decision tests run without Browser. Computing a decision changes nothing. No path erases the arriving tab's draft. A01 passes unchanged.

**Rollback** — Restore the original submission functions. Keep A01.

#### A02a evidence

Ticket 23, done on 2026-12-23 on top of `8ff5d005`, with the [A00](#a00-evidence) host and toolchain. It covers Return, ⌘Return, ⇧⌘Return and the field's Paste and Go. ⇧Return and a clicked row keep their own rules until ticket 24.

`AddressSubmission` holds the field and the facts about the tabs as values, and returns an `AddressDecision`. Browser's `submit` fills it in and `carryOut` does what it says. No behavior changed.

- **Group.** The decision names it, and `open` takes it as `group` instead of reading the field. The other callers that open a loose tab pass `launchGroup`: a clicked row, ⇧Return, a tile and a feed's post. A pop-up passes the group of the window its tab goes to.
- **Site.** `destination(for:site:)` has no default, so each caller says which site it means. This plan expected the other callers to pass none. They do search the site in the field today (D16), so they pass it still. [D16's fix](#d16-evidence) changed that afterwards and renamed three of the tests below.
- **Clearing.** Each case of `carryOut` clears the field in the order its path did before. A command takes over the words waiting in the empty tab it goes to, and `fill` clears the field itself.
- **Isolation.** The rules are on the main actor, because `History.finishedPlace` is. They read no window. `destination` and `otherApp` are passed in, as they read the disk and ask macOS for an app.

##### Map

Callers of `submit(aside:front:)`: Return in Omnibox.swift, ⌘Return and ⇧⌘Return in App.swift, `landSummon`, and the test-only Bench. Caller of `submit(address:)`: Paste and Go in Omnibox.swift. ADT is AddressDecisionTests, AST is AddressSubmissionTests, TDT is TabDraftTests and APT is AddressPrivacyTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| `submit` → destination in each mode, over a page, an empty tab or a peek | The wrong tab changes, or the new one opens behind | AST `testFrom…`, `testThePeeksFieldChangesThePeek`, `testANewTabOverAPeekLeavesBothPages` | ADT `testAnAddressGoesWhereTheFieldWasRaisedFor`, `testAPeeksFieldChangesThePeek` | Yes |
| The same → `open` → group | The tab lands in the wrong group | AST `testTheGroupTheFieldWasRaisedForGetsTheTab`, D07's | ADT, as above | Yes |
| `openTile`, `openFeedItem`, a pop-up → `open` → group | The same | None | AST `testTheGroupTheFieldWasRaisedForGetsATileOrAPost`, `testAPostOverAGroupedPageJoinsNoGroup`, `testAPopUpsPostGoesToTheGroupThatWindowsFieldIsUpFor` | Yes |
| `submit` → `typedAddress`, `dnsRetry`, `httpsGuess` | An address is remembered or retried wrongly | AST `testAnAddress…`, `testAPrivateTabKeepsNoTypedAddress` | ADT `testOnlyAnAddressTypedWithoutItsSchemeIsAGuess`, `testAnAddressFinishedInGreyIsNoGuess` | Yes |
| `submit` → `select`, `fill` | The search is kept as a draft, or the pair takes the wrong tab | TDT `testD05…`, EmptyHalfOpenTabsTests, AST `testCommandReturnOnAnOpenTabLeavesTheEmptyHalf` | AST `testReturnOnAnOpenTabFillsTheEmptyHalf`, ADT `testTheEmptyHalfOfAPairTakesTheTabIn` | Yes |
| `submit` → command → an empty tab with a draft | The arriving tab's words are erased | APT `testACommandLeavesTheWordsWaitingInTheTabItGoesTo` | None needed | Yes |
| `submit` → one of Search's pages, another app's link, a refusal, ⌘K with nothing to pick | A page opens instead, or the field stays or goes | AST and APT | ADT, one for each | Yes |
| `destination(for:)` from ⌘K's own row, the tab editor, both Paste and Go menus and the launcher | Words go to another place than today | None | AST `testTheOtherFieldsSearchTheSiteInTheField`, `testTabSearchsOwnRowSearchesTheSiteInTheField`, `testASmallWindowSearchesTheSiteInTheField`, LauncherTests `testWordsSearchTheSiteInTheWindowsField` | Yes |

**Breaks.** 53 single faults, 21 in the rules and 32 in Browser and the other callers, were built into a disposable worktree and switched on one at a time. Each made at least one test fail, and the build with none switched on passed. One was missed at first: the field left up after an open tab fills an empty half. `testReturnOnAnOpenTabFillsTheEmptyHalf` was added for it.

##### Left as it is

- ⌘Return on the "Open Blank Tab" row does nothing. That row is offered only in ⌘T, where ⌘Return passes over the rows, so no key was found that reaches it. The rule is kept and tested.
- With a site in the field, Return still keeps an address typed after it as one typed, as [D07](#d07-evidence) records.

##### Results

- The gap tests passed on unchanged code and were committed first. No assertion of tickets 13–16 changed. Six calls to `destination(for:)` in AddressTests and AddressEscapeTests now name the site.
- `verify-search` passed with its 17 module tests and 351 XCTest cases. AddressDecisionTests (19 cases) joined `SUITES`. LauncherTests (12) passed too.
- A full SearchTests run in A00's groups had 3,580 passes, 25 skips and 38 failures. The five that fail alone are the same five, and 22 others are in earlier records and passed alone. The other 11 are in ExtensionProxyTests, where a local port was already in use. They passed alone, and their group passed when run again on this code and on the code before it. After that run a mode was renamed, comments were added and tests were tidied. `verify-search` and the scenarios ran on the final code.
- `field_keys.py`, `engine_suggestions.py`, `site_search.py`, `site_search_suggestions.py`, `command_bar.py`, `tab_switcher.py`, `peek_cmd_l.py`, `newtab_floating_group.py`, `new_tab_in_group.py`, `new_tab_escape.py`, `new_tab_grouped_blank.py`, `new_tabs_private.py`, `shift_return.py`, `launcher.py`, `live_folders.py`, `home_tiles.py` and `split_view.py` passed in a hidden debug build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The lint baseline lost `submit`'s entry, and `open`'s went from 74 lines to 73.
- Not measured: field time per key and redraws. Neither typing nor drawing changed.

**Rollback** — Revert the change, after [D16's fix](#d16-evidence). The gap tests, in their own commits before it, pass either way. No saved data changes.

#### D16 evidence

Fixed on 2026-12-23, on top of `4737566b`, with the [A00](#a00-evidence) host and toolchain. The maintainer confirmed the defect the same day.

| Words given while a site is in the address field | Before | After |
| --- | --- | --- |
| Paste and Go from the menu, an address typed in a tab, a small window's Paste and Go, the launcher | Searched for on the site | They go where they would without a site |
| The address field, and ⌘K's own row | Searched for on the site | The same |

`commitTabEdit`, `finishTabEdit`, `pasteAndGo`, Little.swift and Launcher.swift pass no site to `destination(for:site:)`. Only the address field's submission and ⌘K's own row pass `siteChip`.

The three tests that recorded the old behavior for A02a now expect the new one, under new names. Each failed before the fix, on all four routes, and passes after it:

- AddressSubmissionTests `testD16TheOtherFieldsPassOverTheSiteInTheField`, `testD16ASmallWindowPassesOverTheSiteInTheField`
- LauncherTests `testD16WordsPassOverTheSiteInTheWindowsField`

`finishTabEdit` also asks for a destination to see whether there is one. That differs only for a site whose address can't be made into a search, and was not tested on its own.

##### Results

- `verify-search` passed with 351 XCTest cases. LauncherTests, TabEditAsideTests, SidebarPressTests, FieldFinishTests, SiteSearchTests, AddressTests, FileDestinationTests, LittleTitleBarTests and DropTextTests passed too.
- `launcher.py`, `site_search.py`, `site_search_suggestions.py`, `field_keys.py`, `command_bar.py` and `peek_cmd_l.py` passed in a hidden debug build.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed. The full SearchTests run was not repeated.

**Rollback** — Revert the fix with its tests. No saved data changes.

#### A02b evidence

Ticket 24, done on 2026-12-23 on top of `16ef95e5`, with the [A00](#a00-evidence) host and toolchain. It finishes A02.

`take` and `submitToShiftEngine` now ask `AddressSubmission` and hand the answer to `carryOut`. Their own rules and `pageOfField` are gone. `decision(forClicked:)` shares the rules for an open tab, a command and a page with Return on that row. `decision(searchingWith:)` takes ⇧Return's engine as an operation.

| What changes | Before | After |
| --- | --- | --- |
| ⌘K on an empty tab, a click on the address of one of Search's own pages | The page loads in the empty tab, even with that page open elsewhere | It is shown in its own tab, as for Return. The empty tab stays, and from a private window the page opens in a regular one. |
| ⌘L, an address typed, then a click or ⇧Return in the same tab before it answers | The tab kept the typed address and its fallback to http | Both are forgotten, as for a row Return takes |

Both follow from sharing Return's rules, which the ticket asks for. They are not in the list of defects. The second shows only if the address typed first is still loading, so the changelog names the first alone.

##### Map

Caller of `take`: a click on a row in Omnibox.swift. Of `submitToShiftEngine`: ⇧Return and ⇧Enter in App.swift. The test-only Bench also calls `take`. The launcher's functions of the same names are its own. ADT is AddressDecisionTests, AST AddressSubmissionTests, ASKT AddressSubmissionKeysTests, TDT TabDraftTests and APT AddressPrivacyTests.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| Click, ⇧Return → destination in each mode, over a page, an empty tab or a peek | The wrong page is replaced | AST `testAPlaceClicked…`, `testShiftReturn…`, `testD03…`, `testD04…` | ADT `testARowClickedGoesWhereTheFieldWasRaisedFor`, `testShiftReturnGoesWhereTheFieldWasRaisedFor` | Yes |
| Click with another row picked, an ending or a site | Another row is opened | None | AST `testAClickPassesOverTheRowWalkedTo`, ADT `testARowClickedPassesOverAllElseInTheField` | Yes |
| Click → open tab → `select`, `fill` | The page opens twice, or the pair takes the wrong tab | AST `testAnOpenTabPickedIsGoneTo`, EmptyHalfOpenTabsTests | ADT `testAnOpenTabClickedIsGoneToOrBroughtIntoThePair` | Yes |
| Click on a place in the empty half of a pair | The other half is replaced | AST `testAnAddressFillsTheEmptyHalf`, for Return and ⇧Return | AST `testAPlaceClickedFillsTheEmptyHalf` | Yes |
| Click or Return on a row whose tab has closed | Nothing opens, or a tab that is gone is selected | ADT `testATabNoLongerOpenIsAPlace`, for Return | AST `testARowWhoseTabHasClosedOpensItsPageAgain`, `testReturnOnARowWhoseTabHasClosedPutsTabSearchAway` | Yes |
| Click → command → an empty tab with a draft | The arriving tab's words are erased | AST `testACommandClickedLeavesThePage`, APT `testACommandLeavesTheWordsWaitingInTheTabItGoesTo` | ADT `testACommandOrSearchsOwnPageClicked` | Yes |
| Click → one of Search's own pages | The page takes the empty tab | None | AST `testAnInternalPageClickedIsShownInItsOwnTab`, ADT as above | Yes |
| ⇧Return refused | The field goes, or ⌘K ends | AST `testShiftReturnWithNothingTypedIsRefused`, `testShiftReturnInTabSearchWithNothingTypedIsRefused` | ADT `testShiftReturnWithNothingTypedIsRefused` | Yes |
| Click, ⇧Return → `typedAddress`, `httpsGuess` | An earlier address is remembered for the new page | None | AST `testAClickAndShiftReturnForgetTheAddressTypedBefore` | Yes |
| Click, ⇧Return in ⌘T → the next ⌘T | Words already used come back | None | AST `testAClickAndShiftReturnLeaveNoNewTabDraft` | Yes |

Another application's link is only ever what was typed, so a click never hands one over.

**Breaks.** 27 single faults, in the rules, in Browser and in the wiring of the click and ⇧Return, were built into a disposable worktree and switched on one at a time. Each made at least one test fail, and the build with none switched on passed.

##### Left as it is

- In ⌘K with nothing typed, Return on a row whose tab has just closed puts the field away, while a click opens its page again.
- ⇧Return refused left ⌘K up, while Return refused ended it, until [D17](#d17-evidence) was fixed.

##### Results

- The gap tests passed on unchanged code and were committed first. No assertion of tickets 13–16 changed. On the sources of `16ef95e5` two of AST's 70 cases fail, one for each change above: `testAnInternalPageClickedIsShownInItsOwnTab`, for the click on an empty tab only, and `testAClickAndShiftReturnForgetTheAddressTypedBefore`.
- `verify-search` passed with its 17 module tests and 365 XCTest cases. PeekStackTests, AddressCommandTests, FloatingAddressCommandTests, LauncherTests, SplitManyTests, ReopenHistoryTests, TabSwitcherTests, SiteSearchTests, MarkdownRoutingTests and GroupHeadingDropTests passed too. The hosted job [has not run](#hosted-runner). AddressDecisionTests has 26 cases and AddressSubmissionTests 70. The new cases are in suites it already runs, so `SUITES` is unchanged.
- A full SearchTests run in A00's groups had 3,605 passes, 25 skips and 28 failures. The five that fail alone are the same five. The other 23 are in earlier records and passed alone. After that run two private functions in the rules were renamed. `verify-search` ran on the final code, the scenarios on the code before the rename.
- `field_keys.py`, `engine_suggestions.py`, `site_search.py`, `site_search_suggestions.py`, `command_bar.py`, `tab_switcher.py`, `peek_cmd_l.py`, `newtab_floating_group.py`, `new_tab_in_group.py`, `new_tab_escape.py`, `new_tab_grouped_blank.py`, `new_tabs_private.py`, `shift_return.py`, `internal_pages.py`, `return_takes_top.py`, `bookmark_offers.py` and `split_view.py` passed in a hidden debug build.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. The baseline is unchanged.
- Not measured: field time per key and redraws. Neither typing nor drawing changed.

**Rollback** — Revert the change. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### D17 evidence

Fixed on 2026-12-23, on top of `a81e959f`, with the [A00](#a00-evidence) host and toolchain. The maintainer confirmed the defect the same day.

| ⌘K over a page, Return, ⌘Return or ⇧⌘Return refused | Before | After |
| --- | --- | --- |
| The field | Stays up as ⌘L's | Stays up as ⌘K's |
| An address typed there next, then Return | Replaces the page | Opens in a new tab |

`carryOut` ends ⌘K for every decision but a refusal. ⇧Return no longer handles its own. The case is rare: a custom engine that can't be used falls back to the standard one, so ordinary words always have somewhere to go. A lone line break has not, nor have words for a site whose search address is broken. Whether the field lets a line break through was not checked.

AddressSubmissionTests `testD17ReturnRefusedInTabSearchLeavesTheNextOneItsOwnTab` failed before the fix, for all three keys, and passes after it. `testShiftReturnInTabSearchWithNothingTypedIsRefused` and `testTabSearchWithNothingToPickIsPutAway` pass before and after.

Every XCTest suite of `verify-search` passed with its 17 module tests, each suite in its own process and five at a time instead of through the script. With the other suites of [A02b](#a02b-evidence) that is 434 cases. `field_keys.py`, `tab_switcher.py`, `command_bar.py`, `shift_return.py`, `site_search.py` and `peek_cmd_l.py` passed in a hidden debug build. Dependency boundaries, SwiftFormat and strict SwiftLint passed. The full SearchTests run was not repeated.

**Rollback** — Revert the fix with its test. No saved data changes.

### A03 · Give the field one mode

**Depends on** — A02.

**Protect first** — Trace every read and write of `editing`, `launching`, `summoning`, `summonHeld`, `cycling`, `inlineEdit`, `editingPeek`, `launchGroup` and the site in the field, in all files. Cover each `didSet` effect, each row of the transition table, new window tabs, moves between windows, peeks, splits, space switches and the Escape and ⌘W order.

**Change** — Introduce the mode and commands inside Browser. Keep the old flags as read-only computed properties while callers migrate. Replace direct writes, including those in Spaces.swift and Peek.swift, with commands. Move the tests that assign these flags, such as those in CloseKeysTests, FindStageTests and AddressLineLaunchTests, to the same commands.

**Verify and accept** — Invalid combinations cannot be expressed. Every row of the transition table has a test. Opening a mode gives the same rows and selection as in A01. If a contradictory combination remains reachable after D06, document its visible effect before removing it.

**Rollback** — Restore the flags and their writers together.

#### A03a evidence

Ticket 25, done on 2026-12-23 on top of `69154938`, with the [A00](#a00-evidence) host and toolchain. It is the expand step of A03.

`AddressMode` holds what the field is up for, and Browser keeps one as `addressMode`. `openField` sets the mode and then the words, `closeField` closes it with its site, and `walk` and `letGoOfCommand` keep ⌘K's two facts. All the old flags are read from the mode. `editing`, `launching` and `summoning` keep temporary setters for tickets 26 and 27.

- **Moved already.** `launch`, `edit` and `summon` open the field with `openField`. `edit` chose the bar before the field was up, which the mode cannot say, and the other two followed it. Ticket 26 has dismissing and submitting left.
- **Left out of the mode.** Whether the field covers an extension's new tab page. Nothing would read it: `ownBoxWatch` stays with the window and knows its tab.
- **Redraws.** One change to the mode sends one change to the window, where each flag sent its own. Changes within ⌘K send none, as before, and neither does letting go of ⌘ with no ⌘K up. The first version did, on every ⌘ let go of. Reading the change found it, and a test now holds it.

##### Combinations removed

The flags allowed these, and both could be reached. The mode cannot hold them.

| Combination | Before | After |
| --- | --- | --- |
| `summoning` and `editingPeek`: ⌘L over a peek, then ⌘K (D15) | ⌘K and its words go when the peek does | They stay |
| `cycling` without `summoning`: ⌘K walked, then ⌘T or ⌘L with ⌘ still down (D18) | After ⌘T, letting go of ⌘ opens an empty tab. After ⌘L nothing was seen, as no row is picked, unless Return takes the top suggestion. | Letting go of ⌘ does nothing |

##### Map

Readers and writers of the old flags outside Browser: Spaces.swift, Peek.swift, App.swift (`landSummon` on ⌘ released), Omnibox.swift, HomeTiles.swift, LiveFolders.swift and the test-only Bench. APT is AddressPlacesTests here, AMT AddressModeTests, APrT AddressPrivacyTests, AXT AddressExtensionPageTests, AST AddressSubmissionTests and TDT TabDraftTests.

| Row of the transition table, or path | Existing test | Added test |
| --- | --- | --- |
| Space switch | APrT `testD06…`, `testD02…` | None needed |
| New or added split page | APT `testASplitBringsAnEmptyFieldOfItsOwn`, `testAddingAPageToASplit` | None needed |
| Page or link opens a tab in front | APT `testD06TabSearchEndsWhenAPageComesInFront`, TDT `testD02…`, `testD05…` | APT `testClosingTakesTheSiteFromEveryKey` |
| Extension's new tab page | AXT | None needed |
| The edited peek goes away | APT `testTheFieldGoesWithItsPeek`, `testAPeekGoneTakesNoOtherField` | APT `testD15TabSearchRaisedFromAPeeksFieldOutlastsThePeek` |
| ⌘K dismissed on an empty tab | APT `testDismissLeavesAnEmptyTabAndItsWords` | None needed |
| Each key raises its mode, rows and selection, alone or over another | APT `testEachKeyRaises…`, `testWordsGoFromKeyToKey…`, `testTheLastKeyPressedDecides`, `testOnlyThePageAddressIsEditedInTheBar` | AMT `testEachModeHasOnlyItsOwnFacts` |
| ⌘ held, walked and let go of | SummonHeldTests, AST `testLettingGo…`, `testAWalk…` | APT `testAWalkEndsWithTheKeyThatReplacesIt`, `testAWalkDownTheListLeavesTheWindowAlone`, `testLettingGoOfCommandElsewhereLeavesTheWindowAlone`, and the other three in AMT |

**Breaks.** 17 single faults were built into a disposable worktree and switched on one at a time, against the eight suites closest to the mode. 13 made a test fail at once, and the build with none switched on passed. Two more did after APT `testTheWindowIsToldOfEachChangeOfMode` and `testPickingTheTabInFrontTurnsTabSearchIntoThePageAddress` were added for them. The last two change nothing: `launching = false` closing the field, which `dismiss` does next, and `editing = true` over a mode already up, which no caller does.

##### Left as it is

- After a split or a switch to a space with an empty tab in front, the mode is still the page's address and not Closed. [Closing it changes three actions](#closed-on-an-empty-page), so it waits for ticket 27 and the maintainer.
- ⌘K dismissed on an empty tab leaves the page's address up, with ⌘K's rows (D11).

##### Results

- The gap tests passed on unchanged code and were committed first. APT `testD15…` and `testAWalkEndsWithTheKeyThatReplacesIt` failed there and passed after the change. No existing assertion changed.
- Every XCTest suite of `verify-search` passed, each in its own process and five at a time instead of through the script. With PeekStackTests, FloatingAddressCommandTests, TabSwitcherTests, SplitManyTests, CloseKeysTests, FindStageTests, LauncherTests, SnappySpacesTests and HomeTilesTests that is 450 cases. Three tests of APT, and a guard in `landSummon`, came after that run and the scenarios. APT (25), AMT, SummonHeldTests, AST, AddressEscapeTests and AddressWindowsTests passed again on the final code. AddressModeTests joined `SUITES`.
- `field_keys.py`, `field_modes.py`, `field_close.py`, `escape_stops.py`, `tab_switcher.py`, `command_bar.py`, `peek_cmd_l.py`, `new_tab_escape.py`, `newtab_floating_group.py`, `new_tab_in_group.py`, `newtab_extension_ownbox.py` and `space_switch.py` passed in a hidden debug build.
- Dependency boundaries, SwiftFormat and strict SwiftLint passed.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. Nor were the 17 module tests, whose target is unchanged. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### A03b evidence

Ticket 26, done on 2026-12-23 on top of `7eaff6b7`, with the [A00](#a00-evidence) host and toolchain. It is the first migration batch of A03.

⌘T, ⌘L, ⌘K, Escape, ⌘W and Return change the mode with `openField`, `closeField`, `endTabSearch`, `walk` and `letGoOfCommand`. `endTabSearch` is new: ⌘K is over and the field stays up for the page, as an empty tab's does. Nothing wrote `launching` any more, so its setter is gone. Those of `editing` and `summoning` stay for ticket 27.

- **One visible difference, to the window alone.** ⌘T's and ⌘K's fields used to become the page's address for a moment on their way out, and the window was told each time. Put away over a page, they now close in one change. Return in ⌘K still passes through the page's address, because `select` and `open` read the field while they run.
- **Everything else is as it was**, D11 included: ⌘K dismissed on an empty tab leaves its rows.

##### Map

APT is AddressPlacesTests here, AET AddressEscapeTests, AXT AddressExtensionPageTests, APrT AddressPrivacyTests, AST AddressSubmissionTests and TDT TabDraftTests.

| Path moved | Existing test | Added test |
| --- | --- | --- |
| `putAway`: the same key again | APT `testTheTabSwitcherIsBack…`, SummonHeldTests | APT `testPuttingTheFieldAwayGoesThroughNoOtherMode` |
| `dismiss`: Escape | AET, APT `testDismiss…` | The same, and APT `testDismissTakesTheSiteOutOfTabSearch` |
| `closeFront`: ⌘W | AET `testCommandW…`, CloseKeysTests | APT `testPuttingTheFieldAway…` |
| `keepEmpty`: ⌘W on the last empty tab | None found | APT `testCommandWOnTheLastEmptyTabLeavesItsOwnField` |
| `newTab`, `addBlankPrivateTab`: ⌘T without the floating field, ⇧⌘N | AXT, TDT | APT `testANewTabPutsTheFieldAway` |
| `newTab(inGroup:)`: Return on Open Blank Tab in a group's field | AXT `testNewTabInAGroup…` | APT `testANewTabInAGroupPutsTheFieldAway` |
| `carryOut`, `openFromField`, `fill`: Return and clicked rows | AST, TDT | AST `testACommandThatStaysOnThePagePutsTheFieldAway` |
| Typed words go from key to key, ⌘L's address does not | APT `testWordsGoFromKeyToKey…`, APrT `testWordsMoveToAPrivateTab…` | APrT `testThePagesAddressStaysOutOfAPrivateTab` |

**Breaks.** 29 single faults, one for each command moved and one for the words carried, were built into a disposable worktree and switched on one at a time, against up to 13 suites. The build with none switched on passed. Existing tests and the first three added ones caught 18. Seven more were caught after four tests were added for them: a new tab, regular, private or in a group, ⌘W on the last empty tab, and a command that stays on the page. The last four change nothing, because the step beside them closes the field too: `close` after Escape in an empty half, `select` after a tab is picked, and `open` before a trusted extension page, alone or in a group.

##### Left for ticket 27

`select`, `showWithoutField`, `clearField`, `focusPane`, splits, spaces, peeks, bookmarks and links from other apps still write `editing` and `summoning`. Return and Escape reach `select` and `close` after their own command, as any other caller does.

##### Results

- `testDismissTakesTheSiteOutOfTabSearch` and `testThePagesAddressStaysOutOfAPrivateTab` passed on unchanged code and were committed first. `testPuttingTheFieldAwayGoesThroughNoOtherMode` failed there for ⌘T and ⌘K and passed after the change. The other four were added after a break got through. No existing assertion changed.
- Every XCTest suite of `verify-search` passed, each in its own process and five at a time instead of through the script. With the same nine more as in [A03a](#a03a-evidence), that is 459 cases. APT `testANewTabInAGroupPutsTheFieldAway` came after that run, and APT (30) passed with it. The new tests are in suites `verify-search` already runs.
- The twelve scenarios of A03a and `new_tabs_private.py` ran in a hidden debug build. All passed but the last check of `escape_stops.py`, a page's own Escape with no field up. It failed once while a build was running, and the script then passed three times out of three. `newtab_floating_group.py`, `new_tab_in_group.py`, `newtab_extension_ownbox.py` and `command_bar.py` passed again after `newTab(inGroup:)` moved, which came after the first run.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. Nor were the 17 module tests, whose target is unchanged. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change. The gap tests, in their own commit before it, pass either way. No saved data changes.

#### A03c evidence

Ticket 27, done on 2026-12-23 on top of `1c2d3a6d`, with the [A00](#a00-evidence) host and toolchain. It is the contract step of A03.

The setters of `editing` and `summoning` are gone, and nothing can write the old flags. They stay readable until ticket 34. The compiler holds this for sources, tests and Bench alike.

##### Decided by the maintainer

On 2026-12-23 the maintainer chose Closed for the empty page of a split and for an empty tab in front after a switch of space. They now act as other empty tabs do:

- The three actions [listed in A01c](#closed-on-an-empty-page) change as described there.
- With Double click to rename on, one click on such a tab opens its address.
- Words typed there go out of sight with the field when an extension or an agent loads a page into the tab, as on any other empty tab. They used to stay over the page.

⇧⌘V and the rename click are from reading only. The other two have tests.

##### Former writers

APT is AddressPlacesTests here, AXT AddressExtensionPageTests, APrT AddressPrivacyTests, AST AddressSubmissionTests, PCT PinCommandClickTests and TDT TabDraftTests. Tests in bold are new.

| Former writer | Command now | Test that fails without it |
| --- | --- | --- |
| `commandClickPin`, a pin away from its home | `closeField` | PCT **`testCommandClickOnAWanderedPinPutsTheFieldAway`** |
| `startSplit`, `addPaneToSplit` | None: `focusPane` closes the field | APT **`testAnEmptyHalfsFieldIsTheTabsOwn`** |
| `focusPane` | `closeField` | APT `testASplitBringsAnEmptyFieldOfItsOwn` and others |
| `clearField`, a window's only tab moved away | `closeField` | APrT `testD01PrivateWordsDoNotOutstayTheirPage` |
| `showWithoutField`, for `open` | `closeField` | APT `testClosingTakesTheSiteFromEveryKey` |
| `watchOwnBox`, an extension's page | `closeField`, `openField` | AXT, three tests |
| `replaceNewTab` | `closeField` | APT **`testAReplacedNewTabKeepsNoField`** |
| `select` | `endTabSearch`, then `closeField` for another tab | APT `testPickingTheTabInFront…`, `testTheFieldGoesWithItsPeek` |
| `reopen`, `arrive`, `visit`, `openBookmark`, `addPrivateTab` | `closeField` | APT `testD06TabSearchEndsWhenAPageComesInFront` |
| `openTile`, for a pin | `closeField` | TDT **`testATileOfThePinInFrontPutsTheFieldAway`** |
| `pasteAndGo` | `closeField` | AST **`testPasteAndGoPutsTheFieldAway`** |
| `show`, Search's own pages | `closeField` | APrT `testOnlyAnUnusedRegularTabBecomesSettings` |
| `putAwayPeekField`, Peek.swift | `closeField` | APT `testTheFieldGoesWithItsPeek` |
| `showFieldOnArrival`, Spaces.swift | `closeField` | APrT `testD06ASwitchOfSpaceClosesTheField`, **`testTheFieldOfASpacesEmptyTabIsTheTabsOwn`** |
| AddressLineLaunchTests, CloseKeysTests, FindStageTests, APrT | `edit`, `dismiss`, `closeField` | |

[A03b](#a03b-evidence) lists the writers behind the keys and Return.

**Breaks.** 21 single faults, one for each command above, were built into a disposable worktree and switched on one at a time, against up to 17 suites. Existing tests and the two written first caught 17. The other four are caught by the tests added for them. A second `typed = ""` in `startSplit` and `addPaneToSplit` changed nothing when taken out, so it is gone. The control failed once in the second round, where several processes shared the clipboard. Run alone, it passed three times, and the clipboard's own fault was caught alone too.

##### Left as it is

- `closeField()` followed by `typed = ""` is at 28 places. Ticket 29 moves the words with the mode and changes each of them, so they are folded there.
- D11 stays: ⌘K dismissed on an empty tab still leaves the page's address up with ⌘K's rows, where the transition table says Closed.

##### Results

- APT `testAnEmptyHalfsField…` and APrT `testTheFieldOfASpaces…` failed before the change and pass after it. No existing assertion changed. Tests that set a flag use a command or a key instead.
- Every XCTest suite of `verify-search` and 47 more that touch splits, spaces, pins, bookmarks, reopening or peeks passed on the final code, 875 cases, each suite in its own process and five at a time instead of through the script. The changed suites are in `verify-search`, but for PinCommandClickTests, which joined it.
- 20 scenarios passed in a hidden debug build: the twelve of [A03a](#a03a-evidence) but the two on groups, with `newtab_extension_focus.py`, `space_landing.py`, `split_view.py`, `split_many.py`, `split_caret_kept.py`, `home_tiles.py`, `bookmark_new_tab.py`, `reopen_history.py`, `reopen_own_pages.py` and `international_address_field.py`. The three on splits and `home_tiles.py` passed again on the final code.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed. One baseline entry went down with its function, from 63 lines to 62.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. Nor were the 17 module tests, whose target is unchanged. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change with its tests. No saved data changes.

### A04 · Observe field state by property

**Depends on** — A03.

**Protect first** — Trace every view, menu and AppKit update that reads the field, directly or through a computed property. Cover what must refresh for each property, including values that publish nothing today, and what must stay still while typing. Include `Front` and the menus.

**Change** — Convert FieldState to `@Observable` and move the mode and site into it. Update its six direct observers. Browser remains the owner.

**Verify and accept** — Check the floating field, address bar, peek, split view, home tiles, column and menus. Repeat A00's measurements on the same host for the revisions before and after this task. Typing adds no `content`, `window`, `sidebar`, `tabbar` or `row` draws, and ⌘T, ⌘L and ⌘K draw no more than before. Field time per key stays within the baseline tolerance.

**Rollback** — Restore ObservableObject and the published mode without changing A03's commands.

#### A04 evidence

Ticket 28, done on 2026-12-23 on top of `cf0f2993`, with the [A00](#a00-evidence) host and toolchain.

FieldState is `@Observable`, has its own file and holds the mode and the site too. Browser still owns it, and `addressMode` and `siteChip` read and write it. The six views no longer observe it: each is drawn again for the properties its body reads. A walk down ⌘K's list still tells nobody of the mode, and neither does setting the mode it already has.

- **One missed update found by reading.** HomeGrid, HomeTiles and IPhoneAskNewTab read which tab is in front but did not observe Browser. They were drawn again only because `typed = ""` published even with nothing typed, on every change of tab. They observe Browser now, so each of its changes draws them again while they are in sight. The views around them already did that, and the five counted views draw no more, but these three have no counter of their own.
- **The window hears less.** Closing the field, or putting a site in it, no longer sends `objectWillChange`. ⌘T, ⌘L and ⌘K still do, through the focus request that goes with each.
- **The mode and site can be set through `typing`.** `FieldState` has no private setters, as before for the words and rows, so a write there would skip what Browser does with it, such as working out the rows. No source outside Browser sets it. Ticket 29 closes this with the owner.

##### Map

All tests are in AddressRefreshTests, which change one thing at a time with no request for the keys, so that no other change can hide a missed one. The risk is the same throughout: a view left showing the state before, or for the keys, a window where typing goes nowhere. No test found changed the mode alone. Older suites cover each place together with the request for the keys.

| What reads the field | Reads | Test |
| --- | --- | --- |
| Floating field in a pane, on the page and centred on the window | Mode | `testTheFloatingFieldFollowsItsMode` |
| Field over a peek | Mode | `testTheFieldOverAPeekFollowsItsMode` |
| Address bar, in the column and across the top | Mode | `testTheAddressBarFollowsItsMode` |
| Empty tab's own field | Mode | `testAnEmptyTabsFieldFollowsItsMode` |
| The AppKit field's text and placeholder | Site, words, ending, selection | `testTheFieldFollowsItsSite`, `testTheFieldFollowsItsWordsAndRow` |
| The list, with a site's offer and ⌘K's note | Rows, site offer, mode | `testTheListFollowsWhatIsOffered` |
| ⌘T's site tiles | Mode, words | `testTheTilesUnderTheFieldFollowIt` |
| Home tiles, iPhone line, a split's open tabs | Words | `testWhatAnEmptyTabShowsFollowsItsWords` |
| Home tiles and iPhone line | Tab in front | `testWhatAnEmptyTabShowsFollowsTheTabInFront` |
| Who has the keys: the field when it comes up, the page when it goes | Mode | `testTheKeysFollowTheField` |
| Window, column, tabs across the top, menus | Nothing while typing or walking | `testTypingDrawsTheFieldAlone` |

By reading only: no menu item reads the mode, the site or the words, directly or through Browser. `allowsTabSwitcher`, `coversOver` in Fold.swift, the key monitor and MarkdownTextView read them at the moment of an event, so nothing has to refresh.

**Breaks.** Ten single faults, switched on one at a time, were built into disposable copies of the old and the new code: each of the eight properties silent, the words read by the window, and a walk told to it. The control passed on both. On the old code seven were caught at once, and the silent rows, `pickedByTyping` and site after three tests were widened. All ten were caught on the new code. Leaving the three views above unobserved was caught too.

##### Measurements

`Tests/field_redraws.py` on both revisions, three launches of each layout: **all 40 steps drew exactly what they did before**, in all five views. Typing draws none of them, as [A00](#redraw-counts) found. ⌘T, ⌘L and ⌘K draw no more, but no fewer either, though A00 expected fewer: the focus request and the mode were already drawn together.

Field time per key by A00's procedure, old and new in turn, with nothing else running:

| Revision | Launches in order (ms) | Median | Range |
| --- | --- | ---: | --- |
| `cf0f2993` | 2.088, 1.971, 1.952, 2.108, 1.895, 2.071 | 2.021 | 1.895–2.108 |
| This change | 1.741, 2.123, 1.967, 1.967, 1.966, 1.801 | 1.966 | 1.741–2.123 |

The medians differ by 0.055 ms, within the 0.501 ms tolerance.

##### Results

- **macOS 14 was not exercised.** Everything ran on macOS 27.3. The package still targets macOS 14, where Observation is available, but whether an `NSViewRepresentable` there follows what `updateNSView` reads, as AddressField needs, is unverified.
- The tests passed on unchanged code and were committed first, but for the tab in front, the keys and the three widened cases, which came later and passed on a copy of it. AddressPlacesTests counted changes of the mode through `objectWillChange`. They now count them through Observation, and expect the same.
- Every XCTest suite of `verify-search`, with AddressRefreshTests added to it, and 16 more around the field, tiles, peeks and splits passed: 521 cases, each suite in its own process, four at a time instead of through the script.
- 21 scenarios passed in a hidden debug build: the twenty of [A03c](#a03c-evidence) and `field_keeps_keys.py`. The one edit to the sources after them was `OpenTabsUntilTyped` reading the words through Browser. The suites that cover it passed again.
- Two reviews of the change, one against the standards and one against this plan, found no missed update. They led to the test of the keys, that edit and corrections here.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. No test that ran failed. The 17 module tests passed. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change. The tests of its first commit pass either way. No saved data changes.

### A05 · Introduce AddressSession

**Depends on** — A04.

**Protect first** — Trace text and drafts through tab creation, reuse, selection, closing, reopening, private tabs, window moves, shared tabs and session saving. Prove that no path loses words or closes a tab holding them, beyond behavior the maintainer accepted in A01. Words cross into another window only through the deliberate move to a private tab. Private words are neither saved nor restored in a regular context.

**Change** — Give the window-scoped AddressSession the whole FieldState and the new tab draft with its space and privacy. Until A06, Browser still calculates rows and writes them through one temporary session operation. A change of text or site reaches Browser through one injected callback, which recalculates rows and warms the empty tab. Browser passes words between the session and each tab's draft. Handing words to a private tab in another window goes through that window's session as an explicit command.

**Verify and accept** — Two-window and draft cases pass. Construct the session without Browser in its tests, and count calls to the injected callback to confirm that opening a mode with its text calculates rows once. Complete the first manual focus check.

**Rollback** — Return FieldState and the draft to Browser. Keep the mode and decisions.

#### A05a evidence

Ticket 29, done on 2026-12-23 on top of `8784ec52`, with the [A00](#a00-evidence) host and toolchain. The new tab draft is ticket 30's.

FieldState became AddressSession, one per window. Its state can be read anywhere and set only by its commands: `open`, `close`, `endTabSearch`, `joinGroup`, `walkTabSearch`, `letGoOfCommand`, `type`, `setSite` and `pick`. It hears nothing of Browser. One callback, given to it when made, says that the words or the site changed. Browser then works out the rows and, for words, warms the empty tab, as its setters did.

- **Temporary until A06.** `updateRows` is the one way in for what Browser works out: the rows, the ending, the offered site and the picked row with who picked it. Browser's private setters go through it, so the calculation itself is unchanged. `walk`, `stopCompleting` and `lockSiteOffer` stay with it.
- **Temporary until A07.** `typed`, `siteChip` and `picked` can still be set on Browser and forward to the commands. So do `openField`, `closeField` and `endTabSearch`. `closeField` also ends the suggestions, whose session is Browser's until A06.
- **The row and who picked it are set together.** Before, picking by typing first picked the row as if walked to, then said otherwise.

##### Map

The writers of the mode are those of [A03c](#a03c-evidence), and the readers those of [A04](#a04-evidence). This task changes what lies between them and the state.

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| ⌘T, ⌘L, ⌘K → `openField` → mode, then words → rows once | Rows of the key before | `testEachKeyRaisesTheFieldWithItsOwnRows` | `testOpeningAModeWithItsWordsAsksForRowsOnce` | Yes: order, twice |
| Any change of words → rows and suggestions | Rows of other words, private words sent | AddressPrivacyTests, 15 cases | | Yes |
| The same words given again → rows | Rows of the key before | `testEachKeyRaisesTheFieldWithItsOwnRows` | `testTheSameWordsAreHeardAgain` | Yes |
| First letter on an empty tab → its page is made | Made twice, or late | `testAnEmptyTabsPageIsMadeOnceAtTheFirstLetter` | | Yes |
| Tab, Delete, Escape → site → rows, the question dropped | One site's rows or words given to another | `testChangingTheSiteCancelsAPendingQuestionOnce` | `testASiteIsHeardWhenItChanges` | Yes |
| Site put back → past searches read again | Old searches | None | `testASitePutBackOffersWhatWasSearchedForSince` | Yes |
| The same site again | The picked row is lost | None | `testTheSameSiteLeavesTheRowPicked` | Yes |
| Every way of closing → mode, site | The field stays, or its site takes the next words | `testClosingTakesTheSiteFromEveryKey` | `testClosingTakesTheSiteAndLeavesTheWords` | Yes: each |
| Closing → the pending question ends | A request for a field that is gone | None alone | `testClosingTheFieldCancelsAPendingQuestion` | Yes |
| Escape and Return → ⌘K ends, its field stays | The next Return replaces the page | `testDismissTakesTheSiteOutOfTabSearch` | `testTabSearchEndsForThePageAndNothingElseDoes` | Yes |
| New Tab in Group → `joinGroup` | The tab lands in no group | `testTheGroupTheFieldWasRaisedForGetsTheTab` | `testOnlyANewTabJoinsAGroup` | Yes |
| ⌘K held, then let go of | A walk picks nothing | `testAWalkEndsInItsOwnWindow` | | Yes |
| Late engine rows → `updateRows` | Rows never come, or the picked one moves | EngineSuggestTests, 7 cases | | Yes |
| Typing picks a tab, then it is walked to | The field shows the wrong text | `testTheFieldFollowsItsWordsAndRow` | `testATabPickedByTypingLeavesTheWordsInTheField`, `testWalkingToARowEndsThePickByTyping` | Yes |
| Rows, the picked row or the mode change alone | The window works the rows out again, and loses the pick | None | `testRowsAndTheModeAloneAreNotHeard` | Yes |
| `updateRows` → only the parts that changed are told | A key draws more than the field and its list | `testTypingDrawsTheFieldAlone` | `testOnlyWhatChangedIsTold` | Yes |
| Two windows, each with its session | Words cross windows | AddressWindowsTests, 11 cases | `testTwoSessionsShareNothing` | Yes |

**Breaks.** Nineteen single faults on the old code, one at a time. Ten suites missed four of them, which led to the four window tests above. Those were committed first and pass on the old code, where every fault was then caught. The same faults were caught on the new code, where two of the three places that pick a row by typing share a function and so a fault. Six more break the session alone, and AddressSessionTests caught five. The sixth writes rows that came out the same, and changes nothing: the setters Observation generates with this compiler skip equal values by themselves. The check in `updateRows` stays, so as not to depend on that.

##### Results

- 51 XCTest suites, those of `verify-search` with AddressSessionTests and 25 more that use the field: 569 cases passed and 13 were skipped, each suite in its own process, four at a time instead of through the script. The 17 module tests passed.
- 22 scenarios in a hidden debug build, those of [A04](#a04-evidence) and `field_redraws.py`. The redraw counts are those of A04 in every step. Twenty passed at once. `space_switch.py` failed one check, a flick, while four scenarios and four suites ran together, and passed alone.
- `escape_stops.py` fails its last check, "a page done loading keeps Escape", now and then: in 2 of 13 runs of this change and 2 of 13 of the build before it, side by side. It predates this change and is not fixed here.
- Field time per key by A00's procedure, in debug builds, old and new in turn: 1.871–3.539 ms before, median 2.423, and 1.762–2.029 ms after, median 1.968. The old build's last three launches were slow for a reason not found, so this shows no slowdown and proves no gain.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed, with the baseline as it was.
- Two reviews of the change, one against the standards and one against this plan, found no change of behavior. They led to four of the breaks, the field time, a clearer name for `setSite` and corrections here. The XCTest suites ran again after that, the scenarios did not.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. macOS 14 was not exercised. The first manual focus check is ticket 31's. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change. The tests of its first commit pass either way. No saved data changes.

#### A05b evidence

Ticket 30, done on 2026-12-23 on top of `c5dfef85`, with the [A00](#a00-evidence) host and toolchain.

NewTabDrafts, unchanged, is private to AddressSession. Whether the words in the field are used up is the session's too, and Browser only reads it. The window names the place, a space and whether the field is private, because only it knows the tab in front.

- `openNewTab(at:carrying:)` raises ⌘T's field with the words brought along, or those waiting. The waiting ones are taken either way.
- `leaveNewTabDraft(at:)` keeps the words as ⌘T is put away or its space is left.
- `takeNewTabDraft(at:)` hands the waiting words to `launchPrivate`, for its private tab.
- `draftForEmptyTab` is what the window keeps in an empty tab before another comes in front, and nil in ⌘K. `Tab.draft` stays the tab's own.
- `spendingWords` moved from Browser. Browser's own still finds the words waiting in the tab gone to.
- With New tabs are private, `launchPrivate` calls `type` on the session of the window that holds the new tab. Before, it assigned that window's `typed`.

##### Map

APT is AddressPrivacyTests, TDT TabDraftTests and AST AddressSessionTests. The callers are those traced for [D01](#d01-evidence), [D02](#d02-evidence) and [D05](#d05-evidence).

| Path, from trigger to effect | Risk | Existing test | Added test | Fails when broken |
| --- | --- | --- | --- | --- |
| ⌘T put away → `leaveNewTabDraft` → `openNewTab` | Words are lost | APT `testWordsPutAwayComeBackOverTheSamePage` | AST `testANewTabFieldHasTheWordsItWasPutAwayWith` | Yes: left, taken |
| The same, private or in another space | Private words are shown or sent | APT, the `testD01…` cases | AST `testWordsWaitWhereTheyWereTyped` | Yes: each |
| ⌘L or ⌘K, then ⌘T with words waiting | Old words return | None | APT `testWordsBroughtAlongReplaceThoseWaiting`, AST `testWordsCarriedAlongReplaceThoseWaiting` | Yes |
| ⌘T over a field with a site | The site takes the words | AddressPlacesTests `testANewTabFieldStartsWithoutTheSite` | AST `testANewTabFieldHasTheWordsItWasPutAwayWith` | Yes |
| Leaving a space with ⌘T up | Words are lost | APT `testD02NewTabWordsWaitThroughASwitchOfSpace` | | Yes |
| Another tab or space in front of an empty tab → `draftForEmptyTab` → `Tab.draft` | Words are lost, or ⌘K's are kept | TDT, 16 and 4 cases | AST `testTabSearchHasNoDraftForTheTab` | Yes: each |
| A tab picked or a command run → `spendingWords` | The words return as a draft, or move to a private tab | APT and TDT, the `testD05…` cases | AST `testWordsThatWereUsedAreNotKept` | Yes: kept, carried, never ended |
| ⌘T with New tabs are private → the holder's session | Words stay behind, or go to the wrong window | APT `testWordsMoveToAPrivateTabWithoutBeingSent`, `testWordsMoveToThePrivateWindow` | | Yes: waiting words, window |
| The same → `Tab.draft` | ⌘K over the new tab loses them | None | APT `testWordsMovedToAPrivateTabOutlastATabSearch` | Yes |
| A window's only private tab moves away | Its words are lost | APT `testD01PrivateWordsLeaveWithTheirEmptyTab` | | Yes |
| The placeholder left by the last close | It goes with words, or stays without | TDT, the `testThePlaceholder…` cases | TDT `testThePlaceholderStaysForWordsLeftInTabSearch` | Yes |
| Session and window files | Words not sent are saved | None | APT `testWaitingWordsAreNotSaved` | Yes |
| Two windows | Words cross windows | AddressWindowsTests `testTheNextNewTabFieldHasItsOwnWindowsWords` | AST `testWordsPutAwayStayInTheirSession` | Yes |

**Breaks.** The same 20 single faults were built into copies of the old and the new code. The window suites missed three at first on either: the waiting words left when others are brought along, the private tab without its draft, and the placeholder closed whatever the words. A test was added for each. The twentieth, a placeholder that stays without words, was added after review. Every fault is caught on both. AddressSessionTests alone caught the seven tried on it. The four tests in APT and TDT pass on the old code and were committed first.

##### Left as it is

- The placeholder stays for words left in ⌘K when a tab is picked by its row, though they are no draft. A search used in ⌘K lets it go ([D05](#d05-evidence)).
- D08a–D08f, D12 and D13 still lose or misplace words as described in [Suspected Defects](#suspected-defects), and wait for the maintainer.

##### Results

- 54 XCTest suites, those of `verify-search` and others that use the field or a draft: 612 cases passed and 13 were skipped, each suite in its own process, four at a time instead of through the script. The new cases are in suites it already runs, so `SUITES` is unchanged. The 17 module tests passed.
- 30 scenarios passed in a hidden debug build: those of [A05a](#a05a-evidence) and `engine_suggestions.py`, `new_tabs_private.py`, `private_tab_window.py`, `new_tab_in_group.py`, `newtab_floating_group.py`, `space_history.py`, `private_window_lone_blank.py` and `new_tab_grouped_blank.py`.
- `testD05ThePlaceholderDoesNotStayForWordsUsedInTabSearch` failed once while faults ran in parallel, under a fault that should not affect it. It then passed 12 times alone on each version. It waits a fixed 0.05 s for the tab to go, which is the likely cause but not a proven one.
- Dependency boundaries, 18 script tests, SwiftFormat and strict SwiftLint passed, with the baseline as it was.
- Two reviews of the change, one against the standards and one against this plan, found no change of behavior. They led to the name `draftForEmptyTab`, clearer comments, the twentieth fault and corrections here. The XCTest suites ran again after that, the scenarios did not.
- Not run, as the maintainer asked: the full SearchTests, so failures were not compared with A00's list. macOS 14 was not exercised. The hosted job [has not run](#hosted-runner).

**Rollback** — Revert the change. The tests of its first commit pass either way. No saved data changes.

#### A05c evidence

Ticket 31, the first focus check by hand, done by the maintainer on 2026-12-23 on macOS 27.3 (26C62). They used a release build of `f5cc91f9` in an isolated visible world, with two windows side by side.

| Part | Steps, each in both windows while the other held different words | Result |
| --- | --- | --- |
| ⌘T in the floating field | ⌘T, ⌘L and ⌘K, typing after a pause and straight after the key, Escape, the words back at the next ⌘T, Return | No failure reported |
| Going back to a waiting field | Typing after a click on the other window and after ⌘\`, Escape in one window | No failure reported |
| ⌘T on an empty tab | Typing straight after the key, leaving the tab and coming back, Escape twice, Return | No failure reported |

The maintainer reported that everything asked for was checked and works, as one answer and not step by step. They did not say whether [D10](#suspected-defects) was seen, so it stays open. No new ticket was needed. macOS 14 was not exercised.

### A06 · Move rows and completion

**Depends on** — A05.

**Protect first** — Trace each keystroke to its rows and requests, and every reader of rows, selection and completion. Cover each preference that changes the list, history from separate spaces, private tabs, shortcuts, site search, home tiles and late replies.

**Change** — Move the calculation of rows, selection and completion, the offered site and SuggestionSession under AddressSession. Remove A05's temporary row operation and callback for rows. Pass in history, open tabs, `placeOffers`, past searches and preferences as values or narrow operations. `pastSearches` stays with `placeOffers` on Browser.

**Verify and accept** — Phase 01 privacy, cancellation and selection cases pass in both presentations. Each fact has one owner.

**Rollback** — Return the calculation and SuggestionSession wiring to Browser together. Never run two sessions for one field.

### A07 · Retire temporary entry points and audit

**Depends on** — A06.

**Protect first** — Trace each entry point due for removal and list its remaining callers, including Bench, scripts and tests. Remove none while a caller remains. Compare the final call map with the one from A01.

**Change** — Remove the computed flags and forwarding. Move remaining callers, Bench and tests to the final interface. Complete the architecture map.

**Verify and accept** — Repeat the [baseline](../BASELINE.md), A00's redraw counts and the second manual focus check. Apply the [module checklist](../DEFINITION-OF-DONE.md) and the hosted check rule above. Decide whether the rules should become a target, whether `placeOffers` and `pastSearches` need their own owner and whether macOS 14 can be exercised directly. Record the Phase 03 handoff.

**Rollback** — Revert cleanup first, then A06 to A02 in reverse order, keeping the characterization tests and defect fixes.

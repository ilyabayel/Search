# Search architecture modernization

## Problem Statement

A contributor changing which text can reach a search engine must understand window state, network requests and selection behavior. The same window object also manages tab transfers and persistence. Reviewers have to reconstruct which state survives when a tab sleeps, moves or changes sign-ins. A missed dependency can expose history from another space, lose a draft or break restoration.

## Solution

Give each feature an interface that can be exercised independently. Start with the rules for search suggestions. Preserve how Search feels and what it remembers while moving responsibilities in small, reversible changes. Prioritize easier feature work, regression prevention, independent work by agents and contributor onboarding, in that order.

## User Stories

1. As a contributor, I want to test a suggestion rule without opening a window, so that I can change it locally.
2. As a reviewer, I want one owner for each mutable fact, so that I can trace a change to its source.
3. As a browser user, I want my address field selection to survive a late response, so that Return opens the item I chose.
4. As a private browsing user, I want typed searches kept away from suggestion providers, so that private input stays local.
5. As a profile user, I want a merged window to keep profiles separate, so that switching profiles preserves the right sign-ins.
6. As a space user, I want history from a separately signed-in space confined to it, so that visits stay out of other suggestions.
7. As a keyboard user, I want shortcuts to follow the displayed tab row, so that I can predict which tab will open.
8. As a user of grouped tabs, I want split members to stay together after moves, so that my layout survives reordering.
9. As a writer, I want a cancelled transfer to leave my draft in the source window, so that I can resume editing.
10. As a multi-window user, I want a moved page to respond only to its current window, so that commands execute once.
11. As a user returning to a sleeping tab, I want its identity and restorable state preserved, so that I can continue browsing.
12. As an extension user, I want closing one tab to leave other extension pages working, so that they retain their controls.
13. As a returning user, I want saved windows restored once after an interrupted launch, so that I recover my workspace.
14. As a macOS 14 user, I want updates to keep working on my Mac, so that I can continue using Search.
15. As a release maintainer, I want each change to be reversible, so that recovery never requires converting user data.
16. As a new contributor, I want documented responsibilities and verification steps, so that I can work from the repository alone.

## Implementation Decisions

Move feature decisions out of Browser and Tab in reversible pull requests. Preserve macOS 14 support, existing app and plugin products, user-visible behavior, on-disk compatibility, privacy, profile separation and responsiveness. Keep delivering features in unrelated areas. Separate behavior fixes from structural changes so reviewers can evaluate each independently.

- The application composes modules. Each mutable fact has one owner. Keep temporary forwarding methods only until their callers migrate.
- Start within Search. Extract independent modules into Swift 6 targets with narrow interfaces. Keep existing plugin packaging intact.
- Require justification for new global mutable state or third-party architecture dependencies. Review each new target dependency. Keep domain rules independent of UI frameworks.
- Compare before and after using the same workload. Establish performance limits from repeated measurements before using them as gates.
- Stop a migration if privacy, data compatibility or behavior diverges. Capture a failing case and revert the affected change before resuming. Never weaken assertions to make a migration pass.
- Keep window assembly and command routing with the coordinator. A tab owns restoration information, a page owns live resources, and a separate binding connects a tab to its current window.
- Apply row mutations through commands. Preserve one row per window and space, with explicit coordination for shared tabs.
- Pass immutable snapshots to persistence. Keep storage compatibility, ordered writes and synchronous shutdown guarantees.

## Testing Decisions

Start at existing window commands and observe results in the field, tab row or restored window. Test extracted rules through the same interface their callers use. A change in private storage layout should leave these tests valid.

| Scenario | Invariant | Evidence |
| --- | --- | --- |
| Type, switch modes or dismiss the address field | Only eligible text reaches the configured engine. A response belongs to one current query. Preserve keyboard selection. | Controlled replies plus window integration tests |
| Switch space or profile | Use the correct history and website store. Preserve separate histories for spaces with their own stores. | Two profiles and both kinds of space |
| Move, group or split tabs | Preserve identities, pin and group order, valid selection and the order visible to shortcuts and extensions. | Permutation tests and interactive moves |
| Move a live tab between windows | Recheck after awaiting a draft decision. A cancelled move retains its original bindings. | A to B to A and destination closed during confirmation |
| Sleep, wake or close a tab | Retire only resources belonging to that lifetime. Other tabs using a shared controller keep working. | Repeated lifecycle tests with real WebKit |
| Save, quit and restore | Preserve legacy records, avoid duplicates and keep private browsing data out of persistent sessions. | Stored fixtures, interrupted launch and delayed writes |

Use WindowMoveDraftTests for interrupted transfers, SplitManyTests for layout and legacy records, SidePanelRetirementTests for resource cleanup and WindowCarryTests for repeated saves. Use real WebKit where ownership matters. Keep timing and transport deterministic in isolated tests.

## Out of Scope

A wholesale rewrite, a universal shared store, a mandatory third-party framework, new browser features, data format changes and a mass conversion of existing XCTest suites are outside this migration.

## Further Notes

**Status** — Design agreed. Implementation pending. Start with [Foundations](phases/00-foundations.md). See the [roadmap](ROADMAP.md), [baseline](BASELINE.md) and [completion checklist](DEFINITION-OF-DONE.md). See [Search suggestions](phases/01-suggestions.md) for the first feature contract.

Follow the [architecture map](../ARCHITECTURE.md) and [glossary](../../GLOSSARY.md). The guiding decisions are [incremental feature modules](../adr/0001-feature-modules.md), [state ownership](../adr/0002-state-ownership.md), [window bindings](../adr/0003-tab-window-binding.md), [resource budgets](../adr/0004-resource-budgets.md) and [fast feedback](../adr/0005-fast-feedback.md).

Apply the [module checklist](DEFINITION-OF-DONE.md) at each handoff. The program ends when Browser only assembles and coordinates its window, Tab can exist without a live page, feature rules are independently testable and the final audit records evidence for the invariants above. Renaming a type alone does not meet these criteria.

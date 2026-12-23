# Keep builds and tests fast enough to run on every change

How quickly a contributor or an agent sees the result of an edit sets the pace of all other work on Search. Slow checks also get skipped, which lets regressions through. Treat the time to build and to test a change as a budget, alongside the [resource budgets](0004-resource-budgets.md).

## Where we are

These figures were recorded on the same Mac at different revisions. They come from the [baseline](../refactoring/BASELINE.md), the [verification record](../refactoring/VERIFICATION.md) and the evidence for [Phase 01](../refactoring/phases/01-suggestions.md) and [Phase 02](../refactoring/phases/02-address-session.md).

| Work | Recorded time |
| --- | ---: |
| Clean Search build | 85 s |
| Incremental build after a rule edit inside Search | 25 s |
| Incremental build after the same edit in SearchSuggestions | 1.1 s |
| SearchSuggestions module tests | Under 0.02 s |
| Complete XCTest suite in one process | About 25 min |
| The same suite in 85 groups, five processes at a time | 380 s |

Extracting a target is the strongest improvement measured so far. Moving code to another file inside Search has no measured benefit.

## Rules

- **Extract for the feedback loop too.** When choosing the next SwiftPM target, count how often its rules change and how many tests it would free from Search. The ownership and dependency conditions of [ADR 0001](0001-feature-modules.md) still apply. Keep public interfaces small, because changing one rebuilds its dependents.
- **Test rules without the application.** Put a new rule's tests in its module, with no TestWorld, window or web view. Use an integration test for what only the real frameworks can show.
- **Wait for conditions, not for time.** Inject the clock where a rule depends on time. Where a test must prove that nothing happens, control the event that could cause it instead of sleeping.
- **Make tests independent before running them in parallel.** A test that passes alone and fails beside others has shared state to remove. Do not hide it with a retry.
- **Run the narrowest check first.** Run the module's tests while editing, the affected suites before a commit and the complete suite before a merge.

Speed never justifies deleting coverage, weakening an assertion or skipping a required check.

## Budgets

Track five times: a clean build, an incremental build after an edit in Search, the same in a module, module tests and the complete suite. No limits are set yet. Derive them from repeated runs on an idle machine, as ADR 0004 does for resources, and record the kind of edit, because changing a function body and adding a declaration can rebuild different amounts of code.

Investigate a change that makes one of these times worse than the recorded spread. Raising a limit needs its own reviewed change.

## Consequences

More targets mean more interfaces to maintain, so a small feature may stay inside Search. Existing XCTest suites move only with the code they cover. The complete suite cannot become a required check until its known failures and shared state are resolved.

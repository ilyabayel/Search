# Phase 00 · Foundations

## Problem Statement

A green Swift Quality run at the baseline revision says nothing about whether Search builds or its suggestion tests ran. Moving files can also make a top-level source count look better without removing any dependencies. Reviewers need evidence before accepting a large migration.

## Solution

Give each PR a reproducible build, a focused test result and actionable dependency diagnostics. Show complexity separately so reviewers can investigate a warning without blocking unrelated work.

## User Stories

1. As a contributor, I want the same checks locally and in CI, so that I can reproduce failures.
2. As a maintainer, I want measurements tied to a revision and toolchain, so that comparisons are meaningful.
3. As a reviewer, I want moved sources counted, so that a directory change cannot hide dependencies.
4. As a release engineer, I want an unsigned application build, so that fork contributions can be checked without credentials.
5. As a test author, I want empty test discovery to fail, so that a renamed suite cannot silently remove coverage.
6. As a reviewer, I want existing failures distinguished from new ones, so that I can identify regressions.
7. As a module owner, I want illegal framework imports diagnosed at their source, so that I can correct them quickly.
8. As a package maintainer, I want dependency cycles rejected, so that targets remain independently buildable.
9. As a plugin developer, I want valid developer tools dependencies to pass, so that the migration preserves packaging.
10. As a contributor, I want complexity findings reported separately, so that inherited size alone cannot block a fix.
11. As a maintainer, I want new violations tracked individually, so that fixing one cannot conceal another.
12. As a performance reviewer, I want repeated measurements on the same host, so that normal variation is visible.
13. As a privacy-conscious tester, I want disposable fixtures, so that checks never send my browsing data externally.
14. As a release maintainer, I want a rollback for every check, so that a broken job can be removed independently.

## Implementation Decisions

Build and focused test failures, zero discovery in any required suite, missing mandatory checks and dependency violations block acceptance. Complexity findings are advisory. Preserve existing strict checks. F02 and F03 can proceed independently after F01.

## Testing Decisions

Use the verification job as the primary interface. Assert its outcome, discovered suites and diagnostics. Reuse Swift Quality's runner conventions and existing XCTest suites. Test the dependency checker through its command output and exit status with small fixture packages. Keep failing fixtures outside production targets. A clean fixture must pass, a violation must identify the problem and a missing input must produce a distinct diagnostic.

## Out of Scope

Changing application behavior, moving production files, adopting arbitrary performance thresholds, requiring the full integration suite before stabilization and replacing existing formatting or lint tooling.

## Further Notes

**Status** — Planned. Start at F00. Read the [specification](../SPEC.md), [baseline](../BASELINE.md) and [completion checklist](../DEFINITION-OF-DONE.md). Each task is a separate PR. Keep application behavior and source locations unchanged in this phase.

### F00 · Establish comparable measurements

**Depends on** — The recorded source revision in [BASELINE.md](../BASELINE.md). No other task.

**Change** — Extend BASELINE.md with a dated measurement run. Use the package manifest, application and test sources, and the history sample. Count recursively as well as at the top level. Report per-target counts separately and exclude generated files and duplicate symlink paths. Inventory dependencies on Browser, shared state and TestWorld in the suggestion flow. Record runner hardware, Xcode and Swift versions.

**Verification** — Repeat static counts on the recorded revision. On the same host, collect at least three samples of each applicable workload. Use a disposable scratch path per clean build, then repeat the same reversible edit in a throwaway checkout for incremental builds. Run the focused suite below twice and distinguish compilation from test time. Record failures with reproduction steps. Use a disposable profile for UI measurements. Keep pending data explicitly marked until measured.

**Accept** — A second contributor can reproduce the counts and identify the affected dependencies. Publish timings with their range, or list the missing fixture or host. Establish tolerances for measured workloads before using them to block changes. Require a comparable pre-change run before claiming a performance improvement.

**Rollback** — Revert the measurement PR. Discard only the disposable fixtures created for that run.

### F01 · Build and test the application in CI

**Depends on** — F00 for toolchain choice, known failures and timing.

**Change** — Add a macOS verification job alongside Swift Quality. Retain lint and format checks. Use the repository's pinned checkout convention, read-only permissions and a compatible Xcode. Match the intended merge branches explicitly. Set the build timeout from measurements. Keep the job independent of release signing, credentials and external suggestion endpoints.

**Verification** — Build the Search product in a clean checkout and run EngineSuggestTests, SuggestionRowWordsTests and OmniboxTransitionTests. Verify nonzero discovery for each suite. Use a temporary failing fixture to prove a failed assertion fails the job, then remove the fixture. Check the existing Swift Quality job still runs. Record coverage gaps separately, including failures present on the base revision.

**Accept** — The build and passing focused tests gate PRs. Resolve unstable or pre-existing failures explicitly before relying on the check. Record any repository-side branch protection step separately from workflow changes. Keep full integration gating pending until stable.

**Rollback** — Restore the previous workflow and required-check configuration together. Leave existing lint checks intact.

### F02 · Check dependency direction

**Depends on** — F01.

**Change** — Add a small check in the repository scripts and a verification step in CI. Read declared target dependencies from the SwiftPM package dump. Identify domain targets explicitly. Fail on library dependencies on the Search executable, cycles and forbidden domain imports of SwiftUI, AppKit or WebKit. Keep test-to-executable dependencies and developer tools packaging valid. Include the proposed SearchSuggestions rules in fixtures until the target lands.

**Verification** — Exercise a permitted graph, forbidden dependency, cycle, legal test import, conditional and attributed UI imports, and comments that merely mention a framework. Test each fixture without editing production files. Print the target, offending edge or file and corrective action.

**Accept** — The actual graph passes. Every negative fixture fails for the intended reason. Existing violations, if any, are tracked individually so a new one cannot replace an old one unnoticed.

**Rollback** — Remove the new check and its invocation together. Retain build and test jobs.

### F03 · Report complexity without blocking unrelated work

**Depends on** — F00 and F01.

**Change** — Add a separate report using the installed SwiftLint toolchain. Keep the current SwiftLint configuration and its strict baseline intact. Report files over 400 lines, types over 250 lines, functions over 50 lines and complexity above 10. Record counting conventions and distinguish new findings from inherited ones.

**Verification** — Check fixture pairs immediately below and above each threshold. Verify informational findings leave an otherwise green PR green and strict lint errors still fail. Make missing reports visible.

**Accept** — Reviewers can locate findings by file and understand why they were flagged. No blanket baseline regeneration.

**Rollback** — Revert only the report and its configuration.

### Handoff

Review F00–F03 against the [checklist](../DEFINITION-OF-DONE.md). Link the successful run, known failure inventory and measured comparison protocol before [Phase 01](01-suggestions.md).

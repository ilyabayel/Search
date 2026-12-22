# Search Verification (F01–F03)

The `Search Verification / search-verification` job runs for pull requests
into and pushes to `main` and `develop`. The upstream repository uses `main`
and the development fork also uses `develop`. The Swift Format workflow runs
independently on the same branches. Its `swift-format` job checks formatting
and its `complexity-report` job publishes an advisory report.

No hosted job runs strict SwiftLint. `074f3c1d` removed that step on 2026-12-20
and renamed the Swift Quality workflow to Swift Format. Run
`swiftlint lint --quiet` locally and record the result with each change.
Dated evidence in these documents that names Swift Quality describes the
checks of its time.

## Toolchain and timeout

The [F00 baseline](BASELINE.md#f00-run--2026-12-21-utc) measured Xcode 27.2
(27B52), Swift 6.4.2 and arm64 locally. GitHub's generally available
[`xcode-27` image](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)
lists that Xcode at `/Applications/Xcode_27.2.app`. The workflow selects it
explicitly and records the actual OS, host, Xcode, SDK and Swift versions.

The slowest measured clean build took 92.58 s, the separate test build
109.44 s, and the slowest focused run took 8.462 s. Their sum is about
211 s. The initial 20-minute job timeout allows over five times that for
a smaller hosted machine, runner setup, compilation and separate test
processes. This is provisional until the first hosted run supplies timings.
Reassess the timeout on that host before making the check required. As of
2026-12-22 GitHub had not [assigned a machine](phases/02-address-session.md#hosted-runner)
to this job, so do not require it yet.

## Reproduce locally

Use Xcode 27.2 and a fresh checkout for clean-build timings. From the repository
root, with the chosen Xcode active, run:

```sh
rtk xcodebuild -version
rtk swift --version
rtk proxy python3 scripts/verify-search
```

The script builds the SearchSuggestions target alone, then runs
`swift build --product Search` and `swift build --build-tests`. It runs the
SearchSuggestionsTests target (QueryPolicyTests, SuggestionRankingTests and
SuggestionSessionTests) with Swift Testing in one process, which needs no
TestWorld. It then runs each XCTest suite named in the script's `SUITES`
in its own serial SwiftPM test process. They cover engine suggestions, field
transitions and, since Phase 02, where the address field's submissions go and
what Escape, focus, splits, extension pages and other windows do to it. Discovery counts are printed for the module and each
suite. The command
fails for a build error, an assertion failure, an empty required suite or
a discrepancy between the discovered and passed cases.

The workflow uses a pinned checkout with read-only repository contents and
no persisted checkout credentials. SwiftPM builds the executable directly
without release packaging or signing credentials. The focused tests use
TestWorld's temporary profile and local update feed. EngineSuggestTests
constructs endpoint URLs, parses fixtures and exercises the field with a
loopback HTTP origin and a local rejecting proxy. OmniboxTransitionTests uses
an `about:blank` page and a fresh profile whose engine suggestions preference
is off. The other address field suites go to a closed loopback port, or to names under
the reserved `.example` domain that never resolve.

On macOS 15.4 or newer, the same two-window proxy test also verifies
separate extension owners in a fresh process. Run it after building the tests:

```sh
rtk proxy env SEARCH_TEST_SEPARATE_EXTENSIONS=1 swift test --skip-build --filter EngineSuggestTests/testTwoWindowsRequestThroughTheirExtensionProxyOwners
```

To run SwiftFormat and strict SwiftLint, follow [CONTRIBUTING.md](../../CONTRIBUTING.md).

## Dependency boundaries (F02)

Search Verification also checks the declared SwiftPM graph and imports before
building the application. Run the same check and fixture suite locally:

```sh
rtk proxy scripts/install-swift-tools swiftformat
rtk proxy python3 scripts/check-dependency-boundaries
rtk proxy python3 -m unittest discover -s scripts/tests -p test_dependency_boundaries.py
```

The checker reads `swift package dump-package` and uses SwiftPM's described
source membership for domain targets. The pinned SwiftFormat lexer examines
all branches of conditional compilation and reports import locations without
changing sources. The optional positional argument is a package directory,
defaulting to the current directory. Exit status 0 means the check passed,
1 identifies a dependency violation and 2 identifies unavailable or invalid
input (for example, an absent manifest, domain source or lexer).

Register each new independent domain target explicitly in the checker's
`DOMAIN_TARGETS`. The success message names the domain targets it examined,
and a fixture test requires SearchSuggestions among them for this package.
Domain targets also may not import Search, because an undeclared import can
compile when Search's module is already in the build directory. The current
graph has nine targets, one of them a domain target, and no boundary violations.
There are no waived violations. Search, SearchPluginAPI, DevToolsLite,
DevToolsFull and NoWindows have platform responsibilities. SearchTests,
SearchSuggestionsTests and DevToolsFullUnitTests are test targets and may use platform frameworks. In
particular, SearchTests may depend on Search.

On 2026-12-21, the local Swift 6.4.2 and SwiftFormat 0.64.8 run passed the
actual seven-target graph and all ten fixture tests. The negative fixtures
verified cycle and library-edge diagnostics, imports in inactive and active
conditional branches, and distinct errors for a missing manifest, missing
domain sources and unresolved local target dependencies. The positive
fixtures covered developer tools, test dependencies, nested comments,
string literals and excluded sources. The workflow also parsed as YAML.
The hosted workflow run is pending.

F02 is independently reversible by reverting the checker, fixtures and
dependency-check workflow steps. The F01 build and focused tests and the
Swift Format workflow remain in place. No application source, user data or release packaging
changes are involved.

## Advisory complexity report (F03)

The `Swift Format / complexity-report` job publishes a Markdown report to
the job summary and as the `complexity-report` downloadable artifact. The
findings are informational, including those above the strict rule thresholds.
It does not enforce the strict SwiftLint configuration, which runs only
locally. The `swift-format` job checks formatting independently. Keep `complexity-report` optional in branch
protection. A failed report job or missing artifact is visible in Actions.

The pinned SwiftLint 0.65.1 measures both the working tree and a detached
checkout of the comparison revision with the same
[advisory configuration](../../.swiftlint-complexity.yml). On a PR, the
comparison revision is the PR base SHA and the current tree is the tested
merge commit. On a push, the base is the previous branch tip. Manual dispatch
and new branches without a previous tip compare against HEAD.

| SwiftLint rule | Report values above | Counting convention |
| --- | ---: | --- |
| `file_length` | 400 | Physical lines, including blank lines and comments. |
| `type_body_length` | 250 | SwiftLint body lines excluding comments and whitespace, including extensions and protocols. |
| `function_body_length` | 50 | SwiftLint function body lines excluding comments and whitespace. |
| `cyclomatic_complexity` | 10 | SwiftLint counts `if` (including `else if`), `guard`, `for`, `while`, `repeat` and `catch` branches from zero. Switch cases are ignored as in strict lint. Boolean operators and ternaries add no extra count. |

The exact threshold is allowed. Length counts use SwiftLint's body boundaries
and complexity uses its syntax-based counting. The report covers the same
Swift file exclusions as strict lint, including the two linked copies of
DevToolsShared, and honors SwiftLint inline rule directives.

Every finding includes its current repository-relative file, line, column,
rule identifier and measured value. A file-length finding is inherited when
the same file already exceeded the threshold at the base. The other findings
match by file, rule and declaration location, mapping unchanged lines from
the current file to the base file. Each base finding matches at most once.
This preserves inherited findings when earlier lines shift or a measured value
increases, while distinguishing identical method signatures at different
locations. A moved file or changed or moved declaration can appear new, and
repeated identical source blocks can make line mapping ambiguous. Treat the
grouping as a review aid.

Reproduce from the repository root using the desired comparison revision:

```sh
rtk proxy scripts/install-swift-tools swiftlint
rtk proxy python3 -m unittest discover -s scripts/tests -p test_complexity_report.py
rtk proxy python3 scripts/report-complexity --base HEAD
```

For a PR comparison, replace `HEAD` with the base commit SHA. The report command
exits 0 for any number of findings and fails for missing or invalid input,
including a missing Git revision or SwiftLint failure. The temporary base
checkout is removed on completion. No strict baseline entries are changed.

The fixture suite checks values immediately below, at and above all four
thresholds. It also verifies comment and blank-line counting, extension and
protocol body coverage, ignored switch cases, inherited and new findings
after line and length changes, distinct methods with the same signature, a
missing base, and strict lint independence using the unchanged strict
configuration and baseline. The report on 2026-12-21 UTC against
`87e363476a82086d7f2a1b1251750611c9580817` contained 1,332 inherited and zero
new findings locally. Both existing Swift Quality commands passed. A hosted
PR run is pending.

To remove F03 independently, remove the `complexity-report` job from
`.github/workflows/swift-format.yml` and revert its advisory configuration,
script, fixtures and documentation. The `swift-format` and
`search-verification` jobs, their required-check settings and the strict
baseline stay in place.

## Local verification · 2026-12-21 UTC

Starting revision `c9baa6978a95ce5168583d45ba51fd22e71722e1`, same Mac and
Xcode/Swift versions as F00. A clean disposable checkout built Search in
104.41 s. Building the tests in that checkout took 122.12 s. These are
above F00's measured ranges, with fixture verification sharing the host
during the build. No application or test sources changed. The three
individual XCTest runs reported the following results.

| Suite | Discovered | Passed | XCTest elapsed (s) |
| --- | ---: | ---: | ---: |
| EngineSuggestTests | 15 | 15 | 0.146 |
| SuggestionRowWordsTests | 5 | 5 | 0.050 |
| OmniboxTransitionTests | 2 | 2 | 8.149 |

All 22 tests passed, including both OmniboxTransitionTests. After the full
suite run below, rerunning the final verification script passed all 22
again with the same discovery counts. The existing
SwiftLint and SwiftFormat commands also exited successfully. Both workflow
files parsed as YAML.

To exercise the same script's exit status, a disposable SwiftPM package
with a Search executable and the three named XCTest classes was built and
verified first (exit 0). Each subsequent mutation was restored independently.

| Temporary fixture | Result |
| --- | --- |
| Invalid assignment from String to Int in Search | Exit 1, compiler error |
| Failing `XCTAssertTrue(false)` in EngineSuggestTests | Exit 1, failed assertion |
| Rename EngineSuggestTests only | Exit 1, zero discovery in EngineSuggestTests |
| Rename SuggestionRowWordsTests only | Exit 1, zero discovery in SuggestionRowWordsTests |
| Rename OmniboxTransitionTests only | Exit 1, zero discovery in OmniboxTransitionTests |

These fixtures were temporary and are absent from the patch. The hosted
workflow run and required-check setup are pending.

## Existing failures and scope

F00's complete run recorded 40 failures in 31 SearchTests cases, including
OmniboxTransitionTests/testBlankFieldUsesTheWindowCenterWhenRequested, which
passed in the focused runs. The [baseline failure inventory](BASELINE.md#existing-failures)
preserves the individual cases and reproduction command. Each focused
suite now runs in a separate process, giving it a fresh TestWorld and
avoiding contamination by other suites. This addresses the existing risk
for the focused check. Full-suite failures remain tracked for stabilization
before the complete integration suite can become a required check.

F01 repeated `rtk proxy swift test --skip-build` in the disposable checkout.
SearchTests executed 3,269 tests with 26 skips and 40 failures (3 unexpected)
across 31 cases in 1,513 s. DevToolsFullUnitTests passed all four tests.
Thirty of the failing cases matched F00, including the same OmniboxTransitionTests
failure to unwrap an address field. The run also failed
`FoldIconsEdgeTests/testTheTitlesOpenWithoutMovingWhatIsOnScreen` at line 162
(missing tile frame), while F00's `NarrowColumnTests/testTurnedOnWhileInSightTheDoorsMoveToTheirThirds`
passed. Both revisions have identical application and test sources. These
varying results are further evidence that the full-suite gate needs
stabilization.

## Repository configuration and rollback

Adding a workflow produces a check result. A maintainer must separately
configure branch protection or a ruleset for each intended merge branch.
After a successful hosted PR run, require the `search-verification` and
`swift-format` job checks, selecting the GitHub Actions source if offered.
Neither job uses path filters. Verify an ordinary PR can receive both checks.

Rollback the new gate by removing its required check in branch protection
and reverting F01, while retaining the `swift-format` check. No
application data, package dependencies or release configuration is changed.

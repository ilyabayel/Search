# Architecture baseline

Measured at `6549101879e40a87f41b90491c71a25debb89be9` on `task/swift-lint-format`. Local Swift 6.4.2, arm64 macOS. The manifest uses tools 6.0 and Swift 5 language mode for Swift targets. The seven targets include two test targets, SearchTests and DevToolsFullUnitTests. The only workflow here is Swift Quality, which runs SwiftLint and SwiftFormat.

## F00 run · 2026-12-21 UTC

Mac15,6, Apple M3 Pro (11 CPUs, 18 GiB), macOS 27.3 (26C62), Xcode 27.2 (27B52), macOS SDK 27.2, Apple Swift 6.4.2 (swiftlang-6.4.2.1.9), arm64. SwiftPM debug defaults, macOS 14 minimum, no job override. These are local measurements. Re-run on the intended CI host before setting a timeout.

### Measurements

| Workload | Samples in order | Median | Min–max | Span |
| --- | --- | ---: | --- | ---: |
| Clean Search build (s) | 92.58, 84.34, 85.41 | 85.41 | 84.34–92.58 | 8.24 |
| Incremental Search build (s) | 26.26, 26.43, 26.10 | 26.26 | 26.10–26.43 | 0.33 |
| Focused XCTest (s) | 8.462, 8.178, 8.191 | 8.191 | 8.178–8.462 | 0.284 |
| Field rest per key (ms) | 2.531, 2.030, 2.202 | 2.202 | 2.030–2.531 | 0.501 |
| Tab selection (ms) | 5.134, 5.280, 5.501 | 5.280 | 5.134–5.501 | 0.367 |
| Search footprint (MiB) | 61.267, 61.579, 61.361 | 61.361 | 61.267–61.579 | 0.312 |

All six builds succeeded with existing warnings, including Swift 6 actor-isolation diagnostics in Swift 5 mode. One separate test build took 109.44 s. All three focused runs passed 15 EngineSuggestTests, 5 SuggestionRowWordsTests and 2 OmniboxTransitionTests each. The last two include deliberate waits and took 8.274, 8.112 and 8.124 s. The filter selects zero DevToolsFullUnitTests as expected.

### Existing failures

Run `rtk proxy swift test --skip-build --scratch-path ../b3` after the focused runs. On the unchanged revision, SearchTests reported 3,269 tests, 26 skips and **40 failures across 31 cases** (3 unexpected failures). All four DevToolsFullUnitTests passed. For diagnosis append `--filter ClassName/testName` using the list below. Running alone can change the outcome.

**OmniboxTransitionTests.testBlankFieldUsesTheWindowCenterWhenRequested** could not unwrap the field at line 115 in the full run. Both tests passed again with `--filter OmniboxTransitionTests`. The cause is unresolved. The two AgentTrustTests failures check literal source strings in AgentControl.swift and Prefs.swift.

Skip reasons were missing SPEED_OUT (13), no built package designated by SEARCH_TEST_DEVTOOLS (8), checkout outside home, Claude and Node unavailable to their tests, onscreen tests disabled and a WebKit file-pattern refusal (one each).

<details>
<summary>Failing SearchTests cases in execution order</summary>

```text
AgentTrustTests/testOnlyAlwaysTickedAgainLiftsIt
AgentTrustTests/testTheSwitchForgetsWhenTurnedOffOrOn
BookmarkMenuEverywhereTests/testTheDropdownAndTheManagerUseTheBarsMenu
ClosedWindowsHistoryTests/testRestoredWindowKeepsPinsAsPinsNotAsDuplicateTabs
CopyAddressTabTests/testCopyAddressFollowsPeekAndLeavesOtherTabsWhereTheyAre
DownloadLifecycleTests/testARefusedDownloadsFolderAsksOnceAndKeepsThePick
FollowFileTests/testOnlyTheLookAndLayoutAreReadAgain
GroundedMenuTests/testCrossWindowToggleGroundLandsVideoAndClosesAutoMeetPiP
IncreasedContrastTests/testFollowsTheSettingLive
LightsTests/testAButtonMovedWhilePlacingIsPutBack
NarrowColumnTests/testBackForwardAndReloadStayAtTheRowsStartUnlessSpacedOut
NarrowColumnTests/testSpacedOutBackForwardAndReloadEachTakeAThirdOfTheirRow
NarrowColumnTests/testTurnedOnWhileInSightTheDoorsMoveToTheirThirds
NarrowColumnTests/testTurningOnEvenSpacingKeepsTheSameDoors
NarrowColumnTests/testTwoDoorsSpacedOutSplitTheirRowInHalves
NewTabFieldFocusTests/testBlankTabFocusAcrossNewTabAndTabSwitches
OmniboxTransitionTests/testBlankFieldUsesTheWindowCenterWhenRequested
OptInTests/testCardAndWelcomeMarkItShown
PageRoomSeenTests/testAPageInTheRoomIsSeenAndOutOfItIsNot
PinStuckTests/testASquareCalledOffMidCarryIsPutDown
ScreenPermissionTests/testClosingTheLastWindowCancelsWithoutDiscardingItsTabs
SidePanelPrivacyTests/testAPairOfOrdinaryPagesKeepsThePanel
SidePanelPrivacyTests/testAPairOfPrivatePagesHoldsThePanelBack
SidePanelPrivacyTests/testAPrivatePageIsNeverPairedWithAnOrdinaryOne
SidePanelPrivacyTests/testAPrivateTabInFrontHoldsThePanelBack
SidePanelPrivacyTests/testBackOnAnOrdinaryTabThePanelComesThrough
SidePanelPrivacyTests/testClosingThePanelLetsTheHoldGo
SidePanelPrivacyTests/testNoPanelIsNeverHeldBack
SidePanelPrivacyTests/testThePrivateTabAndTheSwitchDecideIt
SidePanelRetirementTests/testClosingTheLastWindowKeepsItsPanel
TabCloseTests/testTabMovedToAnotherWindowIsNotGoneBackTo
```

</details>

## Static measurements

| Metric | Value |
| --- | ---: |
| Swift files directly under Sources/Search | 308 |
| Swift files directly under Tests/SearchTests | 498 |
| Browser.swift lines / @Published occurrences | 18,326 / 83 |
| Tab.swift lines / @Published occurrences | 7,505 / 42 |
| Prefs.swift lines / @Published occurrences | 3,373 / 286 |
| Source files declaring an extension of Browser | 50 |
| Source files mentioning Shared.prefs / Browsers. | 31 / 58 |
| Source files matching a Browser observation declaration | 52 |
| Test files mentioning TestWorld.enter | 345 |
| Test files containing a Sources/Search/ path | 7 |

These proxies include comments and multiple types per file. They describe the current top-level layout. The 2026-12-21 run reproduced every value above and all three history pairs below.

### Recursive source inventory

Count compiler inputs from SwiftPM, including the Objective-C implementation in NoWindows. Each target includes its shared inputs. Of 991 memberships, nine are common to DevToolsLite and DevToolsFull through their Shared links to Sources/DevToolsShared. The union has **982 physical sources** (981 Swift and one Objective-C). The five nested SearchTests sources are under DevTools.

| Target | Direct | Recursive | Exclusive |
| --- | ---: | ---: | ---: |
| Search | 308 | 308 | 308 |
| SearchPluginAPI | 1 | 1 | 1 |
| DevToolsLite | 1 | 10 | 1 |
| DevToolsFull | 158 | 167 | 158 |
| NoWindows | 1 | 1 | 1 |
| SearchTests | 498 | 503 | 503 |
| DevToolsFullUnitTests | 1 | 1 | 1 |

Resolve source paths before intersecting with Git's tracked files. This excludes build output, generated test discovery, headers and resources. Check for newly tracked generated code before repeating. Across the **whole package**, including tests, the six file proxies give 50 Browser extensions, 108 `Shared.prefs`, 91 `Browsers.`, 55 observations, 348 TestWorld.enter and 7 source paths. Compare like scopes and record old and new paths for moves. The history sample follows literal paths.

## Change history

The last 150 eligible non-merge commits exclude matching style, formatting and SwiftLint messages. Counts are commits touching paths, not feature counts.

| First path | Second path | First | Second | Both |
| --- | --- | ---: | ---: | ---: |
| Tab.swift | Browser.swift | 30 | 41 | 17 |
| Prefs.swift | SettingsIndex.swift | 23 | 27 | 21 |
| SettingsIndex.swift | Settings.swift | 27 | 22 | 21 |

### Reproduce at the recorded revision

Run from the repository root in a clean source checkout. The history sample uses HEAD and the static counts read working files.

```sh
rtk swift --version
rtk swift package dump-package
rtk python3 - <<'PY'
import json
from functools import lru_cache
from pathlib import Path
from subprocess import check_output
import re
def git(*args):
    return check_output(['rtk','proxy','git',*args],text=True)
print(git('rev-parse','HEAD').strip())
@lru_cache(maxsize=None)
def contents(path):
    return path.read_text()

src={p.name:contents(p.resolve()) for p in Path('Sources/Search').glob('*.swift')}
tests=[contents(p.resolve()) for p in Path('Tests/SearchTests').glob('*.swift')]
print('Files',len(src),len(tests))
for name in ['Browser.swift','Tab.swift','Prefs.swift']:
    s=src[name]
    print(name,len(s.splitlines()),len(re.findall(r'@Published\b',s)))
source_patterns = [r'\bextension Browser\b',r'\bShared\.prefs\b',r'\bBrowsers\.',r'@(?:ObservedObject|EnvironmentObject|StateObject).*?\bBrowser\b']
for token in source_patterns:
    print(token,sum(bool(re.search(token,s)) for s in src.values()))
for token in ['TestWorld.enter','Sources/Search/']:
    print(token,sum(token in s for s in tests))
log=git('log','-150','--no-merges','--format=format:###','--name-only',
        '--invert-grep','-i',r'--grep=style:\|formatting\|swiftlint')
changes=[set(c.splitlines()) for c in log.split('###')[1:]]
print('Commits',len(changes))
for a,b in [('Tab','Browser'),('Prefs','SettingsIndex'),('SettingsIndex','Settings')]:
    def touched(n):
        return {i for i,c in enumerate(changes) if f'Sources/Search/{n}.swift' in c}
    print(a,b,len(touched(a)),len(touched(b)),len(touched(a)&touched(b)))

package = json.loads(check_output(['rtk','proxy','swift','package','describe','--type','json']))
tracked = {Path(p).absolute() for p in git('ls-files','-z').split('\0') if p}
members = {}
for target in package['targets']:
    root = Path(target['path'])
    paths = {p: (root / p).resolve() for p in target['sources']}
    files = set(paths.values()) & tracked
    direct = len({path for p, path in paths.items() if '/' not in p} & files)
    members[target['name']] = direct, files
all_files = set().union(*(files for _, files in members.values()))
for name, (direct, files) in members.items():
    exclusive = files.difference(*(other for n, (_, other) in members.items() if n != name))
    print(name, direct, len(files), len(exclusive))
print('Unique', len(all_files))
swift = [contents(p) for p in all_files if p.suffix == '.swift']
for token in source_patterns + [r'TestWorld\.enter','Sources/Search/']:
    print(token,sum(bool(re.search(token,s)) for s in swift))
PY
```

## Suggestion dependencies

All three focused XCTest classes import Search and call TestWorld.enter in class setup. TestWorld installs NoWindows, selects a temporary home and probe, redirects the update feed locally and calls Browsers.restoreOnce. This shared setup runs even for value-only cases. The columns describe what the test body sets up.

| Suite and cases | Browser | NSWindow | Production path exercised |
| --- | --- | --- | --- |
| EngineSuggestTests, first 11 | No | No | EngineSuggest.parse (3), endpoint and URL rules with Engine and Store.testing for loopback (3), sendable including secret filtering (5) |
| EngineSuggestTests, field opt-in/private, keyword and chip (3) | Yes | No | NSApplication, WindowRecord, Browser.engineQuestion, shared preferences, private Tab, Keyword.match, SearchSite, Engine and Store-backed test endpoint |
| EngineSuggestTests, past searches (1) | No | No | SiteSearch.pastSearches and words with synthetic History.Trace and SearchSite values |
| SuggestionRowWordsTests, first four | No | No | Suggestion and Omnibox.Row.words for titles, addresses and other row kinds |
| SuggestionRowWordsTests, two docs (1) | No | No | NSApplication and offscreen NSHostingView bitmap comparison of SwiftUI rows |
| OmniboxTransitionTests, both | Yes | Yes | ContentView, shared preferences, floating field placement, split layout, focus and dismissal with a real tab and WebKit |

Browser.prefs aliases Shared.prefs. The three eligibility cases exercise preference mutations and URL construction. They do not drive the live request lifecycle. Browser.askEngine combines current offers and selection with replies from EngineSuggester, rechecking the field and eligibility. EngineSuggest uses ProxyNetwork and an ephemeral session per profile. The separate Tests/engine_suggestions.py probe provides a loopback provider. The focused suite gives no independent transport, race or profile-isolation guarantee.

The incremental edit below touches one production file in Search. A new rule about private tabs or keywords currently goes through Browser.swift in Search and EngineSuggestTests.swift in SearchTests, requiring Browser and TestWorld but no explicit window. Record these costs again after extraction.

## Repeat the run

Create a fresh, short path on the same Mac. Run the static block above before editing. Use a full history and keep other builds and profilers idle.

```sh
run=$(rtk mktemp -d /tmp/search-f00.XXXXXX)
rtk git worktree add --detach "$run/src" 6549101879e40a87f41b90491c71a25debb89be9
cd "$run/src" || exit 1
```

### Build and test

Use SwiftPM's reported build seconds. Each clean build has a new scratch directory, with system caches left warm. Rebuild immediately in that directory after excluding exactly the maximum allowed input length. Restore before moving on, including after interruption. Only run this in the disposable checkout.

```sh
set -e
for i in 1 2 3; do
    rtk proxy swift build --product Search --scratch-path ../b$i
    rtk sed -i '' 's/text.count <= longest/text.count < longest/' Sources/Search/EngineSuggest.swift
    rtk git diff --exit-code --quiet && exit 1
    rtk proxy swift build --product Search --scratch-path ../b$i
    rtk git restore Sources/Search/EngineSuggest.swift
done
rtk proxy swift build --build-tests --scratch-path ../b3
for i in 1 2 3; do
    rtk proxy swift test --skip-build --scratch-path ../b3 \
        --filter 'EngineSuggestTests|SuggestionRowWordsTests|OmniboxTransitionTests'
done
```

Read the parenthesized elapsed time from the 22-case ‘Selected tests’ line for SearchTests, including fixture waits. Check each class separately for nonzero discovery. Keep the test build separate because it also rebuilds restored sources. The isolated suggestion target does not exist yet.

### Hidden application

Package the restored Search product with ad hoc signing. In this throwaway checkout use a copy of build.sh with the third scratch path so packaging can reuse the build.

```sh
rtk sed 's|^SWIFTFLAGS=.*|&; SWIFTFLAGS+=(--scratch-path ../b3)|' build.sh > f00-build.sh
rtk env SEARCH_SIGN_IDENTITY=- bash f00-build.sh debug
rtk env PYTHONPATH=Tests python3 -u - <<'PY'
import re, statistics, subprocess, time
import split_view as sv

if not __debug__:
    raise RuntimeError("Run without Python optimization to validate the fixture")

def ready(tab):
    for _ in range(100):
        row = next(t for t in sv.cmd({"do": "tabs"})["tabs"] if t["id"] == tab)
        if not row["asleep"] and not row["loading"] and row["view"].startswith(sv.BASE):
            assert not row["failure"]
            return
        time.sleep(.1)
    raise RuntimeError(row)

def select(tab):
    start = time.perf_counter()
    row = sv.cmd({"do": "select", "id": tab})
    ms = 1000 * (time.perf_counter() - start)
    assert row["active"] and row["id"] == tab
    return ms

for run in range(3):
    sv.use(f"f00-{run}")
    try:
        sv.setup()
        sv.launch(measure=True)
        pid, = sv.pids()
        state = sv.cmd({"do": "suggest", "on": False})
        assert not state["on"]
        keys = sv.cmd({"do": "field", "text": "coffee shop near", "type": True})
        assert keys["typed"] == "coffee shop near"
        sv.cmd({"do": "suggest", "action": "esc"})
        a, b = sv.page("alpha"), sv.page("beta")
        ready(a)
        ready(b)
        switches = []
        for tab in [a, b] * 10:
            switches.append(select(tab))
            time.sleep(.25)
        for _ in range(5):
            result = sv.cmd({"do": "sleep", "id": a})
            assert result["asleep"]
            select(a)
            time.sleep(1)
            ready(a)
            select(b)
            time.sleep(1)
        time.sleep(8)
        out = subprocess.check_output(["rtk", "proxy", "footprint", "-f", "bytes",
                                       "--noCategories", "-p", pid], text=True)
        mib = int(re.search(r"phys_footprint:\s*(\d+)", out)[1]) / 2**20
        print(statistics.median(k[1] for k in keys["ms"]), statistics.median(switches), mib)
    finally:
        sv.quit()
        sv.wipe()
PY
```

Each run uses a fresh hidden split_view world with SEARCH_MEASURE enabled, suggestions disabled, synthetic input and two loopback pages. The probe prints three values per world.

- **Field** is median milliseconds per character from insertion start until the run loop rests, including SwiftUI updates and Core Animation commit. Exclude initial editor setup.
- **Switch** is median milliseconds for 20 alternating selections of loaded tabs, measured over the local socket through active-tab confirmation. It includes IPC and excludes subsequent paint.
- **Memory** is the Search process physical footprint in MiB after five background sleep and foreground wake cycles of alpha, back on beta, with eight extra seconds to settle. Exclude WebKit helpers. This single endpoint cannot establish a leak.

Keep the three samples in launch order. If a check fails, retain the error and repeat the whole series after fixing the fixture. Keep trace runs separate from these timings.

### Instruments diagnostic

A separate SwiftUI recording of the hidden app produced 321,565 update rows over 20.829947 s (15,438/s, median duration 833 ns). This includes all update types and idle time. Rows can nest. It is one diagnostic trace, so a three-run trace comparison remains pending. Visible first paint also remains pending because the hidden probe has no display-frame marker.

To repeat, launch a fresh world as above. Immediately after obtaining the PID start `rtk proxy xcrun xctrace record --template SwiftUI --attach "$pid" --time-limit 20s --output field.trace --no-prompt` in a separate process. Wait six seconds from command launch, then perform the field and tab operations through the 20 selections. Omit the sleep cycle and wait for recording to finish before cleanup. Use a fresh trace path each time.

```sh
rtk proxy xcrun xctrace export --input field.trace \
    --xpath '/trace-toc/run[@number="1"]/data/table[@schema="swiftui-updates"]' > updates.xml
```

Count Search rows in the exported table and divide by the actual duration in `rtk proxy xcrun xctrace export --input field.trace --toc`. Take the median of the second column in nanoseconds, resolving duration references by XML id. Keep traces local and discard after analysis. The XML alone took 1.6 GiB.

## Comparing a migration

Repeat both revisions on the same host with matching toolchain, configuration, inputs and settling intervals. Use the equivalent rule after a move and document its new path. Compare medians and min–max ranges. For each workload use the observed baseline span (maximum minus minimum) as an initial investigation tolerance. If a new median worsens by more than that amount, repeat both series in reverse order and inspect outliers. Do not gate on three samples. Validate the tolerance across independent runs on the intended runner and agree on it before enabling a gate. Require a comparable pre-change run for any improvement claim.

Reverting this document requires no data changes. After collecting results, leave the disposable checkout, remove its temporary packaging script and worktree, and discard only that run's scratch directories and logs.

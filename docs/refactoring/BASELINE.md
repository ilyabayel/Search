# Architecture baseline

Measured at `6549101879e40a87f41b90491c71a25debb89be9` on `task/swift-lint-format`. Local Swift 6.4.2, arm64 macOS. The manifest uses tools 6.0 and Swift 5 language mode for Swift targets. The seven targets include two test targets, SearchTests and DevToolsFullUnitTests. The only workflow here is Swift Quality, which runs SwiftLint and SwiftFormat.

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

These proxies include comments and multiple types per file. They describe the current top-level layout. Before moving files, add recursive measurements and compare both revisions with the same scope. Track moved paths explicitly so reorganizing files cannot appear to remove dependencies.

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
from pathlib import Path
from subprocess import check_output
import re
def git(*args):
    return check_output(['rtk','proxy','git',*args],text=True)
print(git('rev-parse','HEAD').strip())
src={p.name:p.read_text() for p in Path('Sources/Search').glob('*.swift')}
tests=[p.read_text() for p in Path('Tests/SearchTests').glob('*.swift')]
print('Files',len(src),len(tests))
for name in ['Browser.swift','Tab.swift','Prefs.swift']:
    s=src[name]
    print(name,len(s.splitlines()),len(re.findall(r'@Published\b',s)))
for token in [r'\bextension Browser\b',r'\bShared\.prefs\b',r'\bBrowsers\.',r'@(?:ObservedObject|EnvironmentObject|StateObject).*?\bBrowser\b']:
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
PY
```

## Pending measurements

No build, benchmark or test pass is claimed here. Record results in [F00](phases/00-foundations.md) before comparing migrations.

| Metric | Repeatable comparison |
| --- | --- |
| Build duration | Same machine and Xcode, separate scratch directories. Compare clean builds and rebuilds after the same local rule edit. |
| Test duration | Time a built test subset separately from compilation. Record selected cases, counts and failures. Establish the isolated suite baseline once it exists. |
| Memory and responsiveness | Same disposable profile and local fixtures. Record field typing, tab switching and repeated sleep/wake in Instruments. Compare memory after settling and SwiftUI update frequency and duration. |
| Feature locality | For a representative eligibility change, record production files and targets touched, global dependencies and whether the test creates a window. |

Keep raw samples, median and range with the hardware, OS, toolchain and revision. Agree on thresholds after characterizing noise. Avoid treating a missing measurement as zero.

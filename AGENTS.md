# Working on Search

- Prefix shell commands with `rtk`, including each command in a pipeline. Use `rtk proxy` for unfiltered output.
- Read [the architecture map](docs/ARCHITECTURE.md) and [the glossary](GLOSSARY.md) before changing ownership or dependencies. Follow [the decisions](docs/adr/).
- Keep each migration independently reversible and working on macOS 14+. Preserve behavior, saved data, privacy, profile isolation and performance.
- Group new code by feature. Give each piece of state one owner. Pass new modules the values and operations they need. Keep domain rules free of SwiftUI, AppKit and WebKit.
- Keep new standalone features out of Browser extensions. During extraction, forward old entry points to the new owner and remove them once callers migrate.
- Follow the [migration roadmap](docs/refactoring/ROADMAP.md) and [completion checklist](docs/refactoring/DEFINITION-OF-DONE.md). Justify new global mutable state and review each new target dependency. Repeat the architecture audit after each major phase.
- Check source paths in tests, build scripts, release scripts and the lint baseline before moving files. Update affected references in the same change.
- Add tests for behavior being moved. Run the affected tests and build the changed products. Report what you could not verify. Keep lint and formatting checks passing without expanding the baseline to hide new issues.
- Use Swift 6 language mode for new independent targets and Swift Testing for their isolated tests. Keep existing XCTest coverage. Follow the [migration and lifecycle rules](docs/ARCHITECTURE.md#safe-extraction).
- Update the architecture map and affected module documentation when responsibilities or dependencies change. Keep project vocabulary in the glossary.

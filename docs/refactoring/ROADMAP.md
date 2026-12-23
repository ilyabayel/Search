# Migration roadmap

[Specification](SPEC.md) · [Measurements](BASELINE.md) · [Acceptance](DEFINITION-OF-DONE.md)

Phase 01 is complete locally, and its hosted checks are pending. The Phase 02 design is agreed. Later stages are planned. Each row may take multiple independently reversible PRs. Follow this order initially. At each stage review the remaining dependencies and record any change of sequence here.

| Phase | Work | Exit evidence |
| --- | --- | --- |
| 00 | [Foundations](phases/00-foundations.md) | Repeatable measurements, build and test checks, verified dependency rules |
| 01 | [Suggestions](phases/01-suggestions.md) | SearchSuggestions works in isolation and both field presentations retain behavior |
| 02 | [AddressSession](phases/02-address-session.md) | Field state, completion and command handling have one owner. Focus and shortcuts work across windows. |
| 03 | Preferences | Toolbar availability and reasons agree. Live reload checks approved key paths independently of formatting. |
| 04 | ScriptRegistry | Installation and removal agree across content worlds. Shared extension controllers retain their handlers. |
| 05 | PageSession | Sleep and wake preserve tab identity. Stale page events are ignored. |
| 06 | TabWindowBinding | Moving a tab twice delivers each event once to the current window. Cancellation preserves original bindings. |
| 07 | TabOrdering and TabSelection | Normalization is idempotent, keeps split members together and preserves each ID exactly once. |
| 08 | TabCollection | All row mutations use commands. Undo, groups, pins, twins and extension indices agree. |
| 09 | SessionPersistence | Legacy snapshots round-trip. Owner changes, quit and interrupted restoration preserve the intended rows. |
| 10 | Remaining Browser responsibilities | Inventory each extension. Assign feature logic to named owners and document justified exceptions. |
| 11 | WindowCoordinator | Review remaining dependencies, remove obsolete forwarding, rename the coordinator and repeat end-to-end checks. |

## Speed and resource work

This work supports [ADR 0004](../adr/0004-resource-budgets.md) and [ADR 0005](../adr/0005-fast-feedback.md). It runs beside the phases and does not change their order. All of it is planned. Take the measurements on an idle machine, in a clean checkout.

| Task | Work | Depends on | Exit evidence |
| --- | --- | --- | --- |
| P01 | Measure idle CPU, wakeups, energy and memory with 1, 10 and 40 tabs | None | Repeated runs of `Tests/idle_energy.py`, with and without `--plain`, in the [baseline](BASELINE.md) |
| P02 | Measure build and test times | None | Repeated clean and incremental builds, covering a body edit and a new declaration in Search and in a module, plus the complete suite |
| P03 | Set limits for both | P01, P02 | Limits with their medians and spreads recorded beside the baseline |
| P04 | Add the grouped runner for the complete suite to `scripts/` | None | One documented command runs every case and reports any that did not run |
| P05 | Remove shared state and fixed waits from tests, slowest and least stable suites first | P02, P04 | Cases that failed only beside others pass in their groups, with the same coverage |
| P06 | Review repeating timers against ADR 0004 | P01 | Each has an owner, an end and a tolerance, or a recorded reason |
| P07 | Replace the iCloud sync check of the tab rows with an event | Phase 08 | No 30 second row check, and a tab change still reaches other Macs |
| P08 | Choose the next target to extract by how much build and test time it saves | P02, each phase review | The phase review names the candidate and its expected saving |
| P09 | Add automated gates | P03, hosted runner | Limits hold across independent runs on the machine that enforces them |

## How to run a phase

1. Take the next task whose dependencies have passed. Record the starting revision and the tests that protect it.
2. Submit one reviewable change. Keep unrelated formatting, path changes and feature additions separate. Keep each intermediate revision buildable.
3. Attach test results, measured changes and a rollback procedure to the PR. If rollback spans dependent changes, revert consumers first.
4. At the phase review, repeat the [baseline](BASELINE.md), inspect ownership and apply the [checklist](DEFINITION-OF-DONE.md). Record unresolved risks and detail the next phase using what the migration revealed.

Only phases 00, 01 and 02 are broken down into tasks. The [Phase 02 handoff](phases/01-suggestions.md#phase-02-handoff) records whether FieldState can remain the sole source of displayed results and which address commands still require window access. The order of the remaining phases is unchanged.

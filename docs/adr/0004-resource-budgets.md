# Hold Search to resource budgets

Search should cost almost nothing while nobody is using it. Small additions such as a polling timer or a wider view update rarely look expensive in review, but together they drain a battery. Treat idle CPU time, wakeups, energy and memory as behavior that a change can break, and measure them like any other regression.

## Priorities

When goals conflict, prefer them in this order:

1. Security, privacy and saved data
2. Correct behavior
3. Responsiveness
4. Energy and memory
5. New features

Saving energy never justifies losing a draft, interrupting a call or dropping a download. A new feature has to fit the budgets.

## Rules

- **React to events.** Poll only when the system or the owner of the state offers no event, and say why beside the timer.
- **End work with its reason.** The owner of a repeating timer, observer or animation stops it once its purpose ends. Give repeating timers a tolerance of at least 10% of their interval unless they need exact timing. Drive animations from the display link and stop them when they settle or go out of sight.
- **Keep the main thread for input and drawing.** Move file, network and other unbounded work off it. Synchronous saves at shutdown remain the exception.
- **Update only what changed.** Views observe the narrowest state they draw, using Observation as [ADR 0002](0002-state-ownership.md) decides.
- **Expect pages to fail.** A page that hangs or ends must leave the window and other tabs working. Validate what arrives from pages, extensions, agents and synced files where it enters Search.

## Budgets

[idle_energy.py](../../Tests/idle_energy.py) reports CPU, idle and interrupt wakeups, billed energy and memory for the Search process, its WebKit helpers and their total. Set budgets for the Search process and the total with 1, 10 and 40 quiet tabs. Run the same pages with `--plain` to see what WebKit costs without Search.

No limits are set yet. Record repeated runs in the [baseline](../refactoring/BASELINE.md) first, then derive each limit from the median and the observed spread. Follow the baseline's rules for comparing revisions, and add an automated gate only after the results prove stable on the machine that will run it.

Once a limit is set, a change that exceeds it is fixed or reverted before other work builds on it. Raising a limit is a separate, reviewed change that says what people get in return.

## Consequences

Changes that add timers, background work, observers or live pages need a before and after measurement, which makes them slower to land. Existing polling stays until its feature is extracted. For example, iCloud sync checks the tab rows every 30 seconds because nothing announces their changes, and TabCollection can later provide that event.

The probe never shows a window, so it cannot measure drawing or a page in use. Those costs need separate measurements before they can have budgets.

Tab sleep keeps its current rules. Slowing or suspending heavy background pages before they sleep needs its own decision, because it can interrupt pages that work in the background.

## Sources

- [WebKit on power usage](https://webkit.org/blog/8970/how-web-content-can-affect-power-usage/) and its [performance regression policy](https://webkit.org/perf/)
- [Chromium core principles](https://www.chromium.org/developers/core-principles/)
- [Apple on timers](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/Timers.html), archived in 2016 and the source of the 10% tolerance
- [Firefox on tab unloading](https://hacks.mozilla.org/2021/10/tab-unloading-in-firefox-93/)

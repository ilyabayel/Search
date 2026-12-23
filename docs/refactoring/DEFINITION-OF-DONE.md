# Completion checklist

Use the first section for each PR and both sections when a module is declared migrated. Link evidence in the PR. Explain any item that is inapplicable.

## Each change

- [ ] State the responsibility, scope, dependencies and rollback steps. The change can be reverted without migrating user data.
- [ ] Record the previous behavior and add tests for affected invariants before replacing it. Report existing failures separately.
- [ ] Preserve macOS 14 support, user-visible behavior, privacy, profile isolation, data formats and plugin compatibility.
- [ ] Run the affected builds, tests and CI checks. Attach commands, toolchain, results and any unverified scenarios.
- [ ] Review new dependency edges and any global mutable state. Explain concurrency exceptions. Add no new violations or blanket lint suppressions.
- [ ] Compare affected workloads with the [baseline](BASELINE.md). Investigate material regressions before merging.
- [ ] For new timers, background work, observers or live pages, attach idle measurements before and after, as [ADR 0004](../adr/0004-resource-budgets.md) describes.
- [ ] Test new rules without TestWorld, windows or fixed waits, or explain why that is impossible. See [ADR 0005](../adr/0005-fast-feedback.md).
- [ ] Update ownership, paths, vocabulary and architecture documents when affected.

## Each completed module

- [ ] One owner controls each mutable fact. Callers use a small interface and cannot bypass its invariants.
- [ ] Dependencies are explicit. No whole Browser or Tab is passed where narrower inputs suffice.
- [ ] Domain rules run in isolation. Real adapters retain integration coverage. Feature-specific privacy and data integrity cases pass.
- [ ] Resource owners cancel work, reject stale results and tolerate repeated cleanup when applicable.
- [ ] All callers, including diagnostics and tests, use the final interface. Old implementations, temporary forwarding and duplicate state are gone.
- [ ] Required checks pass on the final revision. New targets have their own tests and enforced dependency direction.
- [ ] Repeat the architecture audit. Record before and after measurements, remaining risks and the next decision in the phase review.

## Evidence template

| Revision and workload | Before | After | Interpretation or follow-up |
| --- | --- | --- | --- |
| Affected tests and CI run | | | |
| Dependencies and ownership | | | |
| Relevant performance measurements | | | |
| Rollback verification | | | |

# Give a tab's window bindings their own lifetime

A live page can survive a move between windows, while its delegates, subscriptions and window commands must follow the destination. Give those connections a separate owner, TabWindowBinding, so moving a tab can replace its window connections without rebuilding a compatible page.

## Consequences

Keep the original bindings while checking eligibility and awaiting any draft confirmation. Revalidate both windows, tab ownership and destination storage after waiting. Only a confirmed, still valid transfer may detach the source, cancel window-specific requests and attach the destination. Preserve existing handling for a tab already represented in the destination through Twins.

Reuse the live page when storage permits. Preserve the existing rebuild path for a change of sign-ins. Test a move from A to B and back to A. Each page event must reach only the current window exactly once. A cancelled move or a destination closed during confirmation must leave the source connected.

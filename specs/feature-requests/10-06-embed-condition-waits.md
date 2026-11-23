# Bounded condition waits

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Driver request](03-driver-protocol.md) and the existing bounded-wait TODO.

Dependencies: [Connection fairness](10-04-embed-connection-fairness.md); use the driver error/capability conventions.

## Contract and scope

Start with selector presence/absence and bounded deadlines. Define whether selectors with dynamic state are supported. MutationObserver alone does not detect all focus, checked-state, or other selector changes; either add bounded appropriate checks or reject/document a narrower condition.

Check immediately, report elapsed time and useful timeout details, and bind the wait to its document generation. Clean up timers/observers on completion, timeout, navigation, close, and disconnect. A completed cancellation must not claim the wait may still run. Do not extend that guarantee to arbitrary evaluate calls.

## Implementation checkpoints

1. Set supported conditions, timeout range, and terminal error contract.
2. Implement main-frame waits with explicit cleanup and document identity.
3. Add CLI behavior and independent wire tests; extend to frames only after frame targeting lands.

## Acceptance and verification

- Immediate match, delayed insertion/removal, never-matching timeout, and invalid selector.
- Test supported dynamic selector states without relying solely on DOM attribute changes.
- Navigation/close/disconnect ends the wait and releases observers/timers; stale callbacks cannot satisfy a new document's wait.
- A waiting client does not prevent another client from making the awaited page change.
- Use monotonic deadlines and bounded tolerances; do not assert exact elapsed milliseconds.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Animation seeking, visibility-aware actionability, mutation retries, and arbitrary wait-script execution.

# Messaging parity across native backends

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Emit request](01-emit-function.md), [subscription request](02-turf-on-signal-feature-request.md), and existing messaging port TODOs.

Dependencies: Use the existing macOS behavior as the compatibility baseline. Independent of the new pane API.

## Contract and scope

Port one-shot emit, bounded retention/replay, AbortSignal subscriptions, publish/recv, and polling listen support to Linux and Windows. Preserve exact-URL replay, document identity, handler failure isolation, independent cursors, and explicit loss/session reporting.

Advertise capability only when the backend implements it. A queued or delivered message is not a rendered-frame acknowledgment. Keep application request/reply routing separate.

## Implementation checkpoints

1. Extract a shared contract from the macOS regressions without weakening current semantics.
2. Port delivery/retention and test navigation races.
3. Port reverse delivery/cursors and run concurrent-listener/overflow fixtures.

## Acceptance and verification

- JSON edge cases, handler throws/rejections, AbortSignal pre-abort/unsubscribe/replay, and retained byte/topic limits.
- Reload and navigation cannot replay data into the wrong document or overwrite a newer retained value.
- Independent listeners, filtered cursor advancement, overflow loss, and session mismatch behave consistently.
- Disconnect/close/flood scenarios retain bounded memory and compatible diagnostics.
- Run raw-wire and turfctl tests natively on all supported backends.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

JSONL ingestion, handler replies, automatic cross-frame routing, and an event-stream transport redesign.

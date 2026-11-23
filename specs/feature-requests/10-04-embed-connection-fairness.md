# Independent automation connections

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/00-feature-requests.md and x/ghostty-turf-agent-comments.md; existing idle-client TODO.

Dependencies: No pane dependency. Complete before server-side waits become a default driver operation.

## Contract and scope

Let independent clients progress while another connection is idle, partially writing, slowly reading, or awaiting JavaScript. Start with macOS, where the known serialization blocks clients. Keep UI mutations on the native thread.

Specify per-connection/request limits, total queued bytes, response ownership, and mutation ordering. Separate transport concurrency from simultaneous conflicting page mutations. Disconnect cancels transport ownership but does not imply cancellation of arbitrary page JavaScript. Preserve recv cursor and loss semantics.

## Implementation checkpoints

1. Define ordering, overload, disconnect, and timeout behavior with explicit bounds.
2. Implement bounded connection handling and isolate response state.
3. Run independent raw-socket tests, then verify equivalent pipe/socket behavior on other backends.

## Acceptance and verification

- An idle or fragmented client cannot block another client's info/evaluate request.
- A long promise and a slow response reader do not monopolize unrelated requests.
- Overload fails predictably within declared memory bounds; another client can recover afterward.
- Concurrent navigation/close/evaluation produces documented ordering and no wrong-client responses.
- Disconnect and shutdown release descriptors and pending transport work; existing pubsub cursor tests still pass.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Gateway discovery, operation transactions, and cancelling arbitrary JavaScript execution.

# Explicit-session gateway

Status: Deferred design. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/ghostty-turf-agent-comments.md and the existing explicitly configured gateway TODO.

Dependencies: [Connection fairness](10-04-embed-connection-fairness.md), driver identity contracts, and evidence that direct clients need coordination.

## Contract and scope

Design an optional broker for explicitly supplied Turf endpoints. Define session naming, ownership, connection reuse, operation grouping, deadlines, and isolation before selecting a daemon model. Preserve promise-aware evaluation and distinguish timeout from cancellation.

Do not infer sessions from process names or scan globally. A broker must not widen endpoint access or silently route commands to a replacement session. Keep terminal permissions and application pane naming in the host.

## Implementation checkpoints

1. Collect concrete coordination failures remaining after direct-client improvements.
2. Write a protocol/lifecycle proposal and a small test broker for explicitly configured endpoints.
3. Only implement a production broker after the proposal demonstrates value and bounded resource use.

## Acceptance and verification

- Two configured sessions remain isolated through reconnect, endpoint replacement, and process restart.
- Grouped operations have documented ordering without claiming transaction rollback.
- Slow clients, failed sessions, and large replies do not starve unrelated sessions.
- Unauthorized/unconfigured endpoints fail clearly; use only disposable sockets and directories in security tests.
- Shutdown releases owned sockets while leaving externally owned Turf processes intact unless explicitly requested.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Global discovery, executable-name assumptions, terminal grids/PTY control, and a universal browser gateway.

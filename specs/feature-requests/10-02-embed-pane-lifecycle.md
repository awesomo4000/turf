# Host-owned pane and lifetime API

Status: macOS implementation verified; other platforms deferred. Updated 11/23/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/01-feature-requests.md sections on attachment, lifecycle, input ownership, and language-neutral bindings.

Dependencies: [Package export](10-00-embed-package-export.md) is complete.

## Contract and scope

Provide an opaque pane handle attached to a host-owned native container. Start with one pane and a minimal native host. Specify attachment/detachment, main-thread requirements, host event-loop wakeups, and ownership without exposing private Objective-C owner classes.

Define the Zig API and a versionable language-neutral ABI together. State string and buffer lifetimes, request IDs, document generations, callback dispatch, and shutdown ordering. Every async request has one terminal outcome. Define how hosts drain cancellation before releasing callback context; never call freed host state. Report navigation failure and WebContent termination without silent reload.

Keep the existing standalone Window API compatible. Explicitly report any unsupported concurrent-pane behavior.

## Implementation checkpoints

1. Write the ownership/ABI contract and a small C or Zig host that owns its event loop.
2. Implement macOS attach, resize, detach, and close with explicit lifecycle events.
3. Exercise a second pane or explicitly reject it before native allocation; do not silently share global state.
4. Verify Linux/Windows feasibility and record capabilities before promising matching attachment behavior.

## Acceptance and verification

- Create/attach/detach/destroy repeatedly without leaked handles, observers, threads, or checked allocations.
- Close, navigate, and terminate WebContent during pending callbacks; no stale success or callback into destroyed context.
- Pending work completes while the host is idle, without mouse movement or a polling animation.
- Assert focus preservation and valid keyboard/IME ownership; reject wrong-thread calls predictably.
- Build the foreign-language fixture using only public ABI declarations and release each returned allocation once.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Pane layout, PTYs, Lua-specific runtime state, compositor effects, and full transform/detail support.

## Implementation record

The initial macOS implementation and limits are documented in
[the pane API contract](../embedding-pane-api.md). The hidden C/Zig fixture, visible native input/composition, real WebContent
termination/recovery, repeated ownership checks, and ASan/UBSan runs passed on
macOS. See the contract for commands, versions, measurements, and IME coverage
limits. Other-platform feasibility remains deferred at the user's request.

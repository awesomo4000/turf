# Driver contract and selector clicks

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Driver request](03-driver-protocol.md), narrowed to protocol documentation and main-frame selector clicks.

Dependencies: Documentation can start now; connection fairness is independent. Frame clicks follow the frame work item.

## Contract and scope

Publish a protocol reference with transport/framing, errors, limits, versioning, methods, and capabilities. Keep turfctl help consistent. Drivers must not depend on injected script names or private content worlds.

Add main-frame selector clicks through the existing native input path. Specify scrolling, first-match/client-rect selection, clipping, returned coordinates, hidden-window behavior, and covered elements. Do not substitute DOM click. Preserve existing coordinate clicks.

Do not automatically adopt request 03's proposal to weaken messaging compatibility. Record stable and experimental guarantees deliberately before changing promises to existing users.

## Implementation checkpoints

1. Document existing behavior and add raw-socket conformance fixtures.
2. Implement selector measurement and native dispatch with structured errors.
3. Add CLI support/help and run the same contract on each backend.

## Acceptance and verification

- Click an element below the fold and verify the page receives native trusted input at returned coordinates.
- Test missing/invalid selectors, display:none, zero-area elements, clipping, scrolling, and an obscured target.
- Reject mixed selector/coordinates; preserve existing modifier and coordinate behavior.
- Run direct protocol tests independently of turfctl and separate CLI argument/output tests.
- Check that info advertises only implemented methods and optional parameters.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Frames, shadow-root query syntax, auto-retry of mutations, and broad actionability heuristics.

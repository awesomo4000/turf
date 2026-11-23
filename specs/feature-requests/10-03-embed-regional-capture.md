# Direct embedded regional capture

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Embedded capture request](04-embedded-pane-region-capture.md) and x/01-feature-requests.md capture/hold requirements. Request 04 remains the detailed capture contract.

Dependencies: [Pane lifecycle](10-02-embed-pane-lifecycle.md).

## Contract and scope

Expose asynchronous capture directly on a pane, without a socket or standalone window. Reuse the existing regional screenshot implementation and its rect/selector/padding rules. Return owned in-memory PNG with actual region, pixel dimensions, effective scale, document identity, and request identity.

Use the lifecycle contract for cancellation and release. Detect supported stale-document/geometry cases without claiming an atomic DOM/render snapshot. Do not focus, scroll, resize, or modify the page. Document browser-only capture boundaries and media/alpha limitations.

## Implementation checkpoints

1. Extract or reuse the shared native capture path without changing socket results.
2. Expose the owned PNG result through the pane ABI and Zig wrapper.
3. Add a native consumer that decodes and places the image using returned metadata.
4. Run a downstream binding demonstration separately from Turf core tests, then port the native API.

## Acceptance and verification

- Compare direct API and socket captures of static colored fixtures at fractional coordinates and high DPI.
- Test padding, clipping, invalid selectors, offscreen bounds, and unchanged whole-view behavior.
- Navigate, move/resize the target, or close during capture; check documented stale/cancel results and buffer cleanup.
- Measure latency and allocations at a stated region size and request rate; verify bounded in-flight work.
- Assert no focus change. Demonstrate that host overlays are absent from browser-only capture.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Raw RGBA, GPU texture sharing, zero-copy claims, video capture, and Turf-managed frame holding.

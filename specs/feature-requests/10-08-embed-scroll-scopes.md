# Scoped scrolling and effective pane geometry

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/01-feature-requests.md scrolling controls, scrollbar audit, and input-ownership requirements.

Dependencies: [Pane lifecycle](10-02-embed-pane-lifecycle.md).

## Contract and scope

Expose effective per-axis content bounds, gutters, and native scrollbar policy. Investigate separate controls for user scrolling and native-bar visibility that preserve CSS layout, scroll offsets, and zoom. Report unsupported combinations explicitly.

Use scope tokens so an older operation cannot restore controls still suppressed by a newer one. Restore prior policy, not a hard-coded default. Define wheel/trackpad momentum, scrollbar dragging, keyboard scroll, pinch, and host-consumed gesture behavior separately. Keep trusted programmatic automation usable and avoid double delivery to host and browser.

## Implementation checkpoints

1. Build platform probes for geometry and actual scrollbar painting/dragging.
2. Specify supported scopes, restoration, event routing, and close/navigation cleanup.
3. Implement macOS scopes, then verify backend capability differences before porting.

## Acceptance and verification

- No overflow, horizontal only, vertical only, and both-axis overflow; include RTL, nested scrollers, and custom scrollbar CSS.
- Always-visible and overlay policies preserve layout/offsets; do not change user system preferences for a test.
- Verify painted/draggable controls visually and with input, not only scrollWidth values.
- Overlapping scopes, cancellation, navigation, and close restore only the valid prior state.
- Momentum and pointer crossings retain the declared host/browser ownership; automation still scrolls when allowed.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Host gesture recognition policy, page CSS rewrites, and detail rendering transactions.

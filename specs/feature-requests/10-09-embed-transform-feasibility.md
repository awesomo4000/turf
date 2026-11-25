# Live transform and completion feasibility

Status: Investigation, initial macOS public-API probe passed. Updated 11/24/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/01-feature-requests.md live transforms, detail changes, event-loop integration, and resize audit.

Dependencies: [Pane lifecycle](10-02-embed-pane-lifecycle.md). Can be brought forward if an embedder is blocked on zoom.

## Contract and scope

Determine what public native APIs can guarantee before designing a portable transform/detail API. Probe translation and uniform presentation scale separately from browser layout zoom and render detail. Include attachment order, visual/input clipping, and native host resize behavior.

Measure available completion signals and distinguish assignment, layout, capture, and actual presentation. Document private APIs used by downstream experiments as evidence, not supported Turf dependencies. Produce a capability/limitation matrix for macOS, Linux, and Windows; untested entries stay unknown.

## Implementation checkpoints

1. Create an isolated native host probe with browser content and host foreground controls.
2. Measure coordinate alignment, event-loop wakeups, completion timing, and native backing allocation behavior.
3. Write an evidence report with commands, versions, screenshots/traces, supported guarantees, and rejected assumptions.
4. Use that report to accept or narrow the next two work items before implementation.

## Acceptance and verification

- Fractional/high-DPI scale, offscreen clipping, resize, selection/caret, context menu, and input hit testing.
- Foreground host controls remain interactive after attachment/wrapper changes.
- Gesture momentum ending without new mouse input still wakes pending native work.
- Zoom-out/reversal allocation measurements distinguish encoded captures from native backing memory.
- A weaker completion signal is labelled accurately; failure to prove a render fence is a valid investigation outcome.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Shipping a universal render fence, GPU sharing, or committing to private WebKit APIs.

## Investigation record

[Source findings and pending native probes](../embedding-transform-evidence.md).
The downstream experiment depends on private fixed-layout and presentation
selectors; no equivalent public guarantee has been demonstrated yet.

The 11/24/2026 probe verified layout-preserving container scale, native hit-tested
clicks, overlapping host control routing, input clipping, resize/reattach, and
80 scale reversals on a 1x display. Page zoom/magnification did not preserve the
CSS viewport. See the evidence report for measurements and remaining Retina,
visual/input, momentum, completion, and GPU-memory gates. No transform API is
promised yet.

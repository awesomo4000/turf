# Same-origin frame targeting and identity

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Driver request](03-driver-protocol.md) and the existing frame/navigation-identity TODO.

Dependencies: [Driver actions](10-05-embed-driver-actions.md); wait integration additionally requires [condition waits](10-06-embed-condition-waits.md).

## Contract and scope

List frames and target same-origin nested frames for evaluation, selector capture/click, and supported waits. Keep coordinate requests in main-viewport points. Define frame/document identity and stale-target errors across navigation and DOM replacement.

Generated selector paths must disambiguate duplicate IDs/names. Define border, padding, nested scroll, ancestor clipping, and supported CSS transforms. Adding offsets alone is insufficient for transformed frames; reject unsupported mapping rather than silently returning incorrect coordinates. Preserve promise/error serialization behavior in the selected context.

## Implementation checkpoints

1. Implement listing, unambiguous paths, generation checks, and same-origin evaluation.
2. Implement coordinate conversion for the documented transform subset.
3. Integrate captures/clicks/waits and advertise the supported targeting scope.

## Acceptance and verification

- Nested same-origin and cross-origin fixtures, duplicate IDs/names, missing/non-frame matches, and DOM replacement.
- Frame navigation invalidates pending work rather than returning success from the wrong document.
- Compare known click targets and crop pixels with borders, padding, nested scrolling, clipping, and supported transforms.
- Cross-origin access fails explicitly; listing does not invent unreadable URLs/titles.
- Main-frame behavior and returned annotation coordinates stay compatible.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Cross-origin automation, browser tabs, multiple processes, and general shadow DOM traversal.

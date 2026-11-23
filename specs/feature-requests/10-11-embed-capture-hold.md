# Capture-and-hold presentation

Status: Blocked on capture and completion contracts. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/01-feature-requests.md capture-and-hold and repaint masking requirements.

Dependencies: [Regional capture](10-03-embed-regional-capture.md), [scroll scopes](10-08-embed-scroll-scopes.md), and verified [detail transactions](10-10-embed-detail-transactions.md).

## Contract and scope

Hold a bounded image of the visible browser region while the underlying page remains alive for JavaScript, media, networking, layout, and automation. Choose host-managed presentation first if it meets the need; a Turf-managed cover must justify additional native lifecycle complexity.

Track the image's region, scale, document, and request identity. Follow the host's supported translation/scale. Release only on an explicit valid handoff under the documented completion guarantee. Define whether input follows the held geometry or is suspended. Preserve overlapping scope ownership and report content that snapshots omit.

## Implementation checkpoints

1. Implement one in-flight capture/hold per target with explicit replacement and release.
2. Integrate stale-generation prevention and scroll-scope restoration.
3. Add optional opacity fade only after correct handoff is verified.

## Acceptance and verification

- Underlying JavaScript progresses during a hold; page CSS/layout remain unchanged.
- Fractional/clipped high-DPI images align after host translation/scale.
- Older completions cannot release a newer hold; no exposed scrollbar strips flash during handoff.
- Navigation/close/failure/timeout releases owned resources without a false settled success.
- Measure retained image bytes and native backing separately; test snapshot limitations with representative media.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Process suspension, browser GPU surfaces, full host-composed screenshots, and application-specific animation timing.

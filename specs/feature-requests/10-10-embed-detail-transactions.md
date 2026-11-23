# Bounded detail and presentation transactions

Status: Blocked on feasibility. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/01-feature-requests.md completion, bounded work, detail transaction, and lifecycle sections.

Dependencies: [Transform feasibility](10-09-embed-transform-feasibility.md) must establish the supported contract; [pane lifecycle](10-02-embed-pane-lifecycle.md).

## Contract and scope

For supported backends, expose presentation/detail operations with pane, document, and request generations. Report requested, assigned, and completed values plus clamping and the exact completion guarantee. Preserve scroll anchors and define resize coordination with the host.

Coalesce intermediate work, supersede older generations, and provide final settle/commit at gesture or momentum end without idle-delay guesses. Bound native backing allocations as well as queued captures. Detail reduction must precede any zoom-out expansion that would otherwise allocate excessively. Separate failure, cancellation, and WebContent termination from success.

## Implementation checkpoints

1. Freeze the contract justified by the feasibility report, including unsupported cases.
2. Implement a generation-aware bounded scheduler and completion/cancellation events.
3. Exercise it in the minimal native host before adding held-image presentation.

## Acceptance and verification

- Rapid reversal, a new gesture catching an old settle, and old-document completions cannot complete newer work.
- Final momentum end completes while the host is idle; no mouse movement is required.
- Close/navigation/WebContent failure releases pending work and produces explicit outcomes.
- Measure peak memory over repeated high-zoom/zoom-out cycles with stated bounds and warm-up allowances.
- Verify scroll anchors, assigned scale, resize behavior, and input mapping independently of visual screenshots.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Application camera easing, automatic reload, universal completion guarantees, and frame holding.

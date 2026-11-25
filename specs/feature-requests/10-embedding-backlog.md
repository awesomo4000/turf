# Embedding implementation backlog

Initial review 11/21/2026; split into implementation chunks 11/22/2026.
Original reports remain unchanged. The numbered work items below are the working
plan and refine the original proposals where noted. Numbers give a suggested
sequence, not a requirement that independent work wait for every earlier item.
Dependencies in each spec are the actual prerequisites. Unknown platform behavior
must be investigated before it becomes an API guarantee.

The package export is complete in 9a0264a, with native macOS/Linux/Windows build
and runtime verification. The macOS pane implementation in 10-02 is also verified;
its other-platform work is deferred. Remaining entries are planned, investigative,
or deferred; writing these specs does not mark their features implemented.

## Sources and deduplication

| Source | Requests retained here |
| --- | --- |
| `x/00-feature-requests.md` | Zig package export; independent automation clients |
| `x/01-feature-requests.md`, including its later audit | Pane attachment, transforms, capture/hold, scrolling, completion, lifecycle, foreign-language ownership |
| `x/ghostty-turf-agent-comments.md` | Driver usability, frames, waits, uploads, explicit-session coordination; historical errors/diagnostics requests |
| [Navigation policy](00-turf-navpolicy-feature-request.md) | Host control over navigation |
| [Emit](01-emit-function.md) and [subscription cleanup](02-turf-on-signal-feature-request.md) | Existing messaging, remaining ports and streaming |
| [Driver protocol](03-driver-protocol.md) | Protocol reference, selector clicks, waits, same-origin frame targeting |
| [Embedded capture](04-embedded-pane-region-capture.md) | Direct asynchronous capture with image ownership and geometry metadata |

The root `01-feature-requests.md` points to `x/01-feature-requests.md`; it is not
another request. The `x/` directory is ignored by Git. This tracked summary keeps
the decisions available without requiring that directory in a checkout.

## Work items

Each file is a reviewable feature chunk with its own checkpoints and acceptance
checks. Original requests 00 through 04 remain source material; the matching
10-series files define implementation boundaries and deliberate refinements.

| Item | Feature | Status |
| --- | --- | --- |
| 10-00 | [Public Zig package export](10-00-embed-package-export.md) | Complete |
| 10-01 | [Host navigation policy](10-01-embed-navigation-policy.md) | Planned |
| 10-02 | [Host-owned pane and lifetime API](10-02-embed-pane-lifecycle.md) | macOS verified; other platforms deferred |
| 10-03 | [Direct embedded regional capture](10-03-embed-regional-capture.md) | macOS implementation; downstream integration pending |
| 10-04 | [Independent automation connections](10-04-embed-connection-fairness.md) | Planned |
| 10-05 | [Driver contract and selector clicks](10-05-embed-driver-actions.md) | Planned |
| 10-06 | [Bounded condition waits](10-06-embed-condition-waits.md) | Planned |
| 10-07 | [Same-origin frame targeting and identity](10-07-embed-frame-targeting.md) | Planned |
| 10-08 | [Scoped scrolling and effective pane geometry](10-08-embed-scroll-scopes.md) | Planned |
| 10-09 | [Live transform and completion feasibility](10-09-embed-transform-feasibility.md) | Investigation |
| 10-10 | [Bounded detail and presentation transactions](10-10-embed-detail-transactions.md) | Blocked on feasibility |
| 10-11 | [Capture-and-hold presentation](10-11-embed-capture-hold.md) | Blocked on capture and completion contracts |
| 10-12 | [Messaging parity across native backends](10-12-embed-messaging-parity.md) | Planned |
| 10-13 | [Bounded JSONL message input](10-13-embed-jsonl-input.md) | Planned |
| 10-14 | [Bounded chunked upload](10-14-embed-chunked-upload.md) | Planned |
| 10-15 | [Explicit-session gateway](10-15-embed-session-gateway.md) | Deferred design |

Current priority is the Sprawl embedding path: 10-02, then 10-09, then
10-03 and 10-08, followed by 10-10 and 10-11. Navigation policy and the independent
automation improvements remain queued. Keep the pane API small enough to deliver
regional capture before taking on live transforms. Driver work is split into
main-frame actions, waits, and frames; messaging ports, JSONL ingestion, and
chunked uploads are separate deliverables.

The source `x/01-feature-requests.md` explicitly came from experiment 10,
`10-combined-architecture`, on 11/20/2026. Its requested support is split across
10-02 for pane ownership, 10-03 for direct capture, 10-08 for scoped scrolling and
geometry, 10-09 for live transform feasibility, 10-10 for bounded detail/completion,
and 10-11 for held-image handoff. These are existing requests, not new scope inferred
from the experiment. The experiment is the behavioral reference, including its
layout preservation and detail-update ordering.

The generic probe's reattachment/magnification scrollbar defect is documented
separately in the transform evidence report. Further workaround work is deferred
unless it blocks the requested path. Do not block direct capture or basic embedding
on it, and do not mark experiment 10 unsupported from that different test sequence.

Transform feasibility is a stop/go gate. Its valid outcome may be narrower
capabilities or a documented unsupported behavior. Detail transactions and
capture-and-hold must follow what the investigation proves. If an embedder is
blocked on zoom, the investigation can move earlier without promising those APIs.

Lifecycle diagnostics belong within pane, capture, and presentation work rather
than a final cleanup phase. Distinguish failure, cancellation, stale results, and
WebContent termination; never silently reload or label a failed pane settled.

## Already delivered or partly covered

- Structured evaluation errors and bounded console/page-error diagnostics exist
  on macOS, Linux, and Windows. The older agent report predates this work.
- Regional automation screenshots exist on all three platforms. Request 04
  asks for direct embedding access and owned in-memory results, which remain work.
- Native input, viewport/screen information, window placement, and no-focus
  automation exist. Host transforms need additional coordinate and input tests.
- macOS one-shot emit, retention, AbortSignal cleanup, publish/recv, and polling
  listen exist. Streaming input and other-platform messaging remain pending.
- `turfctl` already supplies a Zig CLI/library and evaluation file/stdin input.
  Embedders should not need the old production Python client.
- `x/bugreport.md` describes discarded `performKeyEquivalent:` results. The
  current bridge returns the superclass result; do not reopen it as a feature.
  Keep keyboard regressions as coverage, and require a fresh reproduction for
  any remaining duplicate-event bug.

## Changes needed before accepting the proposals literally

- Request 03's MutationObserver-only wait cannot observe every CSS-selector
  state change. Define a deliberately limited condition or add appropriate
  bounded checks for states such as focus and checked controls. Specify observer
  cleanup on timeout, navigation, close, and disconnect.
- Adding iframe offsets is insufficient for transformed frames. Define supported
  transforms, clipping, and scroll behavior; reject unsupported mappings rather
  than silently clicking the wrong position. Frame paths must handle duplicate
  IDs/names and become stale when their documents change.
- A completed navigation does not mean an application is ready or that pixels
  have been presented. Keep load completion, condition waits, capture completion,
  and presentation completion distinct.
- Request 03 proposes downgrading messaging to an experimental contract that can
  change without a version bump. That is a compatibility decision, not an
  automatic consequence of accepting driver improvements. Existing users already
  depend on messaging; document guarantees before changing them.
- Successful JavaScript/layout callbacks and fixed delays do not prove repaint
  completion. Do not promise a portable render fence based on the private WebKit
  mechanisms used by an external adapter. Report capability and weaker guarantees
  explicitly where necessary.
- Hiding native scrollbars while preserving layout, gutters, and host gesture
  delivery needs platform verification. Test horizontal and vertical overflow
  independently, including RTL and nested scrollers. DOM geometry alone does not
  prove a scrollbar painted or remained draggable.
- A bounded PNG does not bound WebKit backing allocations. Measure both during
  zoom reversal and zoom-out before promising bounded memory.
- Held pixels are visual only. Decide whether input follows the held transform
  or is suspended; never display one geometry while silently targeting another.

## Keep in host applications

PTY creation/routing, terminal grids, shell permissions, pane layout, persistent
application overlays, animation seek hooks, LÖVE shaders/textures and final
composition, renderer decoration hooks, generated web assets, and application
environment-variable cleanup belong to their owning applications. Turf supplies
browser pixels and native integration contracts. It cannot capture host effects
through a browser-only snapshot.

Application authorization policy also stays with the host. Turf should expose
navigation/input hooks and enforce its own transport/lifetime limits without
adopting a terminal-specific permissions model.

## Test gates

Each implementation needs its own small fixture and independent assertions:

- A separate Zig consumer builds without private paths or manually copied native
  bridge wiring. A minimal native host exercises the pane ABI and event loop.
- Close/navigation/process failure during async work completes or cancels it
  predictably, releases buffers/scopes, and never calls a destroyed host object.
- Regional captures match the socket's pixel/geometry contract at fractional
  coordinates and high DPI, with no focus change. Test stale geometry separately.
- Two independent raw-socket clients demonstrate progress while one is idle or
  waiting. Slow readers and overload retain bounded memory and useful errors.
- Driver fixtures cover navigation during waits, nested frames, clipping,
  selector errors, and trusted native input. CLI tests cannot replace wire tests.
- Transform/scroll tests cover actual painted scrollbars, hit testing, momentum
  ending without further mouse movement, stale completions, and repeated zoom
  memory peaks. Include media and document snapshot limitations explicitly.

Start native behavior on macOS, then validate each contract on Linux and Windows.
Advertise unsupported capabilities honestly during porting. Use disposable local
fixtures and preserve the configured display and foreground focus.

## Completion record for each chunk

Before implementation, resolve the contract choices called out in the feature
spec. Before marking it complete:

1. Run its independent acceptance fixtures and the existing tests affected by the
   change. Record commands, platform/backend versions, results, and artifacts.
2. Verify native behavior on each claimed platform. Track unsupported or untested
   ports separately; do not turn a macOS-only pass into an all-platform checkmark.
3. Check error paths, ownership, bounds, and no-focus behavior as applicable.
   Use disposable fixtures under temporary directories. GUI tests take display
   placement from runtime configuration, never committed machine names.
4. Update the feature status, this index, TODO.md, public help/docs, and capability
   reporting together. Keep a short evidence record in the spec or a linked test
   report. Commit a coherent verified chunk when authorized.

Application binding demos can provide integration evidence, but Turf's regression
suite must run without depending on an unrelated application's source checkout.

# Embedding request review

Reviewed 11/21/2026 against the current checkout. This is a proposed order of
work, not a promise that every requested platform behavior is implementable.
Original reports remain unchanged. Status reflects source inspection and the
existing test record; this review did not run new runtime tests.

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

## Recommended order

| Order | Work | First deliverable and reason |
| --- | --- | --- |
| 1 | Export the Zig window library properly | A consumer imports `dependency.module("turf")` with native sources and link dependencies supplied by Turf. Today `turfctl` is exported with `addModule`, while the window library uses `createModule`. Verify with a separate consumer project that never imports private source paths. |
| 2 | Navigation-policy callback | Allow, deny, or explicitly handle navigation while preserving current behavior when unset. Prevent an automation command or link from replacing the host application's UI. Follow the existing TODO refinements for redirects, origin tracking, reentrancy, and accepted-versus-completed results. |
| 3 | Supported host-owned pane and lifetime contract | Establish attachment, detachment, host event-loop integration, main-thread rules, document/request identity, and close/cancel behavior. Start with one pane in a minimal native host. Define a language-neutral ABI and buffer/callback ownership alongside the Zig API. The existing public `Window` API is not a supported arbitrary-host pane API. |
| 4 | Embedded regional capture | Reuse the existing screenshot implementation through that pane API. Return in-memory PNG plus region, pixel size, scale, and document/request identity. Preserve no-focus behavior and stale-capture checks. Raw RGBA and host-managed image overlays can follow. This satisfies request 04 and the capture portion of the zoom report without requiring the whole zoom system. |
| 5 | Automation connection fairness | Stop an idle or long-running client from blocking unrelated clients. Bound connections, requests, queued work, and responses; define mutation ordering and disconnect behavior. Polling `recv`/`listen` solves the reverse-message use case but does not solve general server serialization. Do this before introducing long waits that would worsen contention. |
| 6 | Driver contract and ordinary page actions | Publish the protocol reference and raw-socket conformance tests, then selector clicks and bounded waits, then same-origin frame targeting/listing. Reuse existing frame/wait TODOs. Add document identity so callers can distinguish a stale target from a missing element. Documentation can start before item 5. |
| 7 | Scoped input and effective geometry | Query per-axis content bounds, gutters, and scrollbar policy. Add separately scoped user-scroll suppression and native-bar visibility where supported, with prior-state restoration and overlapping-scope ownership. Preserve programmatic automation and host gesture delivery. This combines the scrolling request, scrollbar audit, and relevant input-ownership requests. |
| 8 | Live transforms and detail/presentation transactions | First investigate what each native backend can actually guarantee. Separate presentation scale from page layout/detail; validate clipping, hit testing, focus/IME, momentum ownership, resize, and completion. Coalesce superseded work and bound native backing memory. Only then add capture-and-hold/release behavior tied to the strongest supported completion signal. |
| 9 | Messaging parity and bulk input | Port emit/retention/publish/recv to Linux and Windows; add bounded JSONL input and chunked upload as separate operations. Preserve loss reporting and opt-in coalescing. These remain useful outside complex native embedding. |
| 10 | Optional session gateway | Explicitly supplied endpoints, ownership, and grouped operations. Defer until direct clients and pane identity are sufficient. No global process discovery or dependency on executable names. |

Items 3 and 8 are architectural work, not small flags. Item 3 should deliver the
minimum needed for item 4 rather than attempting every transform and compositor
feature at once. If a current embedder is blocked specifically on zoom, bring
forward the feasibility investigation from item 8, not an unverified API promise.

Lifecycle diagnostics belong in items 3, 4, and 8, not a separate late cleanup
task. Report navigation failure, WebContent termination, cancellation, and stale
results distinctly. Never silently reload a failed pane or label it settled.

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

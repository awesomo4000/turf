# Transform investigation evidence

Updated 11/24/2026. Initial macOS public-API probes are recorded below; this is not a completed
[10-09 feasibility investigation](feature-requests/10-09-embed-transform-feasibility.md).

The downstream experiment uses a host wrapper's frame/bounds to present the
browser at a different scale. It sets WKWebView magnification for render detail,
and uses private `_layoutMode`, `_fixedLayoutSize`, and `_clipsToVisibleRect`
properties to preserve document geometry while changing native backing geometry.
Its hold-release path uses private `_doAfterNextPresentationUpdate:` before
removing/fading a snapshot cover.

The same helper retrieves private adapter fields named view and hostView through
KVC and locates host-specific overlay/input classes by name. Those are integration
dependencies to eliminate, not API patterns to copy upstream.

Its snapshot mask leaves strips at the right and bottom because snapshots omit
native scrollbars in the reported experiment. It estimates a gutter from scroller
style and assumes a vertical gutter for its fixture. This is not evidence of
correct per-axis geometry for other documents, RTL, or nested scrollers.

The report's native backing-allocation concern is separate from the encoded image
size cap. The new pane foundation supplies ownership and document generations but
does not solve layout preservation, backing memory, or repaint completion.

## Required next probes

- Measure public host-container translation/scale with fractional coordinates,
  high DPI, clipping, native hit testing, caret/selection, and foreground controls.
- Compare magnification and page zoom against stable CSS layout and scroll anchors.
- Identify and measure public completion signals; distinguish snapshot completion
  from the frame presented in the live view. Record unsupported guarantees.
- Exercise native resize and wakeup after momentum ends with no further input.
- Measure native backing allocation peaks through zoom-out and reversals, separately
  from captures. Do not promise a fixed-layout detail API before this is resolved.

The first macOS runtime results are below. Linux/Windows transform and
presentation guarantees remain unknown. Private-selector availability on one
OS release would not establish a supported cross-platform contract.

## Public container probe, 11/24/2026

Run `tests/pane_transform_macos.m` using the command in
[the testing guide](../tests/AUTOMATION.md#macos-transform-investigation).
This investigation reuses the native pane test helpers. It accesses WKWebView
only in the fixture; it does not add native-view access to the pane ABI. Container
frame/bounds, pageZoom, magnification, and snapshots use public APIs. The sole
private selector used by this probe obtains the fixture WebContent PID for
read-only process footprint measurements.

Environment: macOS 27.2.1 arm64, Apple Clang 21.0.0, WebKit 22625.2.8.11.9,
1x display. The window stayed at the selected display's lower-third center and
neither activated the application nor became key. Five container cases used
scales 1, 0.5, 0.75, 1.25, 1 with fractional origins 20.25/30.5 points.

### Results

| Operation | Observed result |
| --- | --- |
| Container frame/bounds scaling | CSS viewport remained 300x190, fixed target width remained 80 CSS pixels |
| Native hit-tested mouse delivery | Exactly one trusted page click per case at the converted target coordinate |
| Foreground host control | A native control overlapping browser content received clicks without delivering an extra browser target click |
| Input clipping | A point inside the browser's bounds but outside its reduced parent did not hit the browser |
| Pane resize | Public set_rect changed CSS viewport to 200x150 |
| Detach/attach under scale | Restored 300x190 logical viewport with existing document/click count intact |
| Browser snapshot under container scale | All five PNGs remained 300x190 pixels; container presentation scaling did not change snapshot dimensions |
| pageZoom 0.5 / 1.25 | CSS viewport became 600x380 / 240x152; this is not layout-preserving presentation scaling |
| magnification 0.5 / 1.25 | CSS viewport also changed; scrollY changed despite resetting it to 250 before each assignment |

The native mouse probe uses AppKit hit testing and dispatches native mouse events
to that responder. It does not establish physical system mouse routing or
candidate-panel placement. The host control is a test subclass that records
mouseDown, not a test of menu tracking or every NSControl action.

Snapshots completed in approximately 14 to 18 ms in this run with
`afterScreenUpdates = YES`. This is a measurement of snapshot completion only,
including polling overhead. It is not a guarantee that a frame has reached the
display. The saved half-scale PNG was visually checked and contained the fixture
button, text input, and colored content. Browser snapshots cannot establish
visual clipping or z-order in the enclosing native window.

A separate phase performed 80 scale reversals with no snapshots. After 16 warm-up
iterations, host physical footprint was 33,195,112 bytes at baseline and peak;
WebContent physical footprint was 18,121,472 bytes at baseline and peak. Both
ended lower. This small fixture showed no sampled growth. Process footprints
include more than backing stores, exclude the separate GPU process, and can miss
transient peaks between samples. They do not prove a backing-memory ceiling or
predict large-document behavior.

The first overlapping-control test used a point on the resized control's edge
and failed. Correcting the fixture to use the control's current bounds center
made the checks pass. No production code was changed for this investigation.

### Decisions and remaining gates

- Public host-container scaling is a candidate for layout-preserving presentation.
  Keep logical pane geometry separate from the host's presentation transform.
- Do not implement independent render detail by substituting pageZoom or
  magnification. This probe observed viewport changes, and magnification moved
  the scroll position. The fixed-layout guarantee remains unproven.
- Direct regional capture can proceed as a separate feature in browser coordinates.
  Return explicit geometry and pixel scale; do not infer host presentation scale
  from the image dimensions.
- Do not describe evaluation completion, layout queries, or snapshot completion
  as a live presentation fence. Capture-and-hold release remains blocked on an
  adequate completion contract.
- Still required: native Retina coverage, visual clipping and native overlay
  composition, transformed caret/selection/context menus/IME candidate placement,
  physical trackpad momentum and idle wakeups, and larger backing/GPU memory probes.
  The 1x/fractional tests do not substitute for a native 2x display.

No new transform API ships from these results. Other platforms remain untested.

## Transformed text and window composition follow-up, 11/24/2026

The extended probe passed native marked-text update/commit at each container
scale. A test-only asynchronous WebKit text-client query reported the first text
rectangle at local coordinates x=27, y=69, height=12 at every scale. Its screen
height was respectively 12, 6, 9, 15, and 12 points. The probe now asserts that
inverse-transformed text geometry matches the baseline within two logical points.
This verifies reported text geometry and composition delivery, not physical IME
candidate-panel placement. The query follows WebKit's
[firstRectForCharacterRange:completionHandler: implementation](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/UIProcess/API/mac/WKWebViewMac.mm)
and remains confined to the fixture.

Optional window-only `screencapture` images were inspected at half scale and with
a reduced parent. The overlapping native control painted above the browser.
The default parent had clipsToBounds=false: despite rejecting input outside its
bounds, it allowed browser pixels to extend beyond them. Setting the public
`container.clipsToBounds = YES` clipped the browser to the 200x150 parent. A sibling
host overlay correctly remained visible outside that container. The pane contract
now states this host responsibility. No private clipping selector is required for
this observed case.

The probe supports `--interactive` after its normal assertions. This explicitly
enables normal click-to-focus activation, offers a scale button, and records
composition/contextmenu events, selection state, and native scroll/momentum events
in interactive.json. Those records require review with human observations and do
not automatically mark physical input or momentum checks passed. Native 2x,
physical candidate placement, momentum completion, and GPU memory remain open.

## Physical input and scrollbar finding, 11/24/2026

The user completed the interactive transformed-pane test and reported that scale
changes, right-click menus, and Japanese IME conversion worked. The recording
contained 22 trusted page events, including three contextmenu events and one
composition start/end sequence. It also recorded 1,224 native wheel events, with
31 momentum-began and 31 momentum-ended events. Final input was `日本語　あっ`.
This confirms physical input and momentum delivery in the fixture. Its periodic
evaluation keeps the host loop active, so this does not separately establish
idle wakeup or a live presentation fence. Candidate placement was not measured.

The reported independent movement of the green block is intentional fixture CSS:
the button/input are position:fixed while the green block is ordinary document
content. However, the overlapping scrollbar thumbs are a reproduced visual
finding, not an expected nested scroller. A follow-up window capture showed two
thumbs in the same right-hand gutter. The DOM audit found only the overflowing
document body, no nested overflow scroller; the native view hierarchy contained
one WKWebView. At final zoom 1, visualViewport.scale was 1 and width was 283
inside a 300-point view.

Stage captures showed one thumb after the pageZoom sequence and overlapping
thumbs after the magnification sequence returned to 1. This narrows the
reproduction to the tested sequence; it does not establish the WebKit root cause
or show that container scaling alone causes it. The probe now saves stage
screenshots, DOM scrolling geometry, and native view geometry when host capture
is enabled. Treat this as an open magnification/scrollbar issue before promising
render-detail changes. Do not hide scrollbars or change system preferences to
make the test appear to pass.

Reloading the same fixture HTML in the existing pane cleared the extra thumb in
the follow-up screenshot. This is diagnostic evidence, not an acceptable automatic
recovery policy: reloading would destroy application state. The cause remains open.

## Standalone WebKit isolation, 11/24/2026

The defect reproduces in `tests/webkit_scrollbar_reattach_macos.m`, linked only
against Cocoa/WebKit. It contains no Turf calls or private APIs. A fresh view
runs magnification 1, 0.5, 1.25, 1 with one scrollbar thumb. Removing the same
WKWebView from its parent, adding it back, and repeating the sequence produces
overlapping thumbs. Both captures are at scrollY=250 and the document sentinel
remains intact. The reproduction uses standards-mode HTML and no container scale,
snapshot API, or pageZoom operation. This establishes a system WebKit reproduction;
it does not identify the internal failing code.

Attempts that did not resolve it: explicit layer backing, hidden reattachment,
a host-loop delay while detached, moving a stable parent wrapper instead of the
WebKit view, layout/display invalidation, enabling allowsMagnification, and
resetting detached geometry. A fresh pane without reattachment stays clean.
No production workaround was added. Reloading still clears the artifact but
loses application state, so it is not an acceptable automatic fix. This remains
an open platform limitation for reattachment followed by magnification.

The standalone fixture records baseline.png, reattached.png, and report.json.
Its exit status indicates successful recording, not that the visual bug is fixed.

## Scope relative to the requested experiment 10 behavior

The source request `x/01-feature-requests.md` explicitly identifies Sprawl
experiment 10, `10-combined-architecture`, as its origin, recorded 11/20/2026.
Its working implementation remains the behavioral reference. The scrollbar
reproduction is a separate finding, not proof that this reference path fails.

Experiment 10 uses host bounds for presentation scale, keeps native detail at
least 1, preserves CSS geometry with fixed-layout controls, orders frame/detail
updates to preserve scrolling, and holds a snapshot until presentation completes.
It reparents into a wrapper on entry and back to the host on exit. The generic
probe instead exercised sub-1 magnification without that fixed-layout contract.
Do not generalize its failure to all reattachment or to the experiment's sequence.

Keep the standalone reproduction and defer further workaround exploration unless
it blocks a requested operation. It does not block direct pane capture or basic
embedding. Continue the requested chunks; assess transform/detail behavior against
the actual experiment when implementing 10-09/10-10. No promise of public-API-only
parity has been established, and no private implementation is adopted by this note.

## Stable default test path

The default probe now uses a clipped, continuously attached container and performs
presentation scaling without WebKit pageZoom/magnification. The 11/24/2026 run
passed layout, native click, host-overlay, composition/caret, and repeated-scale
checks; the final host capture showed one scrollbar thumb. Its interactive mode
starts from that same state rather than inheriting the known diagnostic sequence.

Reattachment, browser zoom, and reload are separate opt-in diagnostic switches,
documented in the test guide. The standalone reproduction remains available.
This separates known engine-defect reproduction from normal feature verification;
it does not claim that experiment 10's full detail transaction is implemented.

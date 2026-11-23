# Transform investigation evidence

Updated 11/22/2026. Source inspection only so far; this is not a completed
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

macOS runtime results for these probes remain pending. Linux/Windows transform
and presentation guarantees remain unknown. Private-selector availability on one
OS release would not establish a supported cross-platform contract.

# Feature request: embedded-pane region capture for host rendering

## Summary

Expose Turf's existing screenshot-region implementation to applications embedding
a Turf browser view. A host should be able to capture a viewport rectangle or
selector, receive pixels plus placement metadata, and render the result itself.
Sprawl needs this through Lua to apply LÖVE shaders to selected browser content.

This is API parity for embedded clients, not a new screenshot feature for the
standalone automation socket. Do not implement a second independent region-capture
engine or require a socket and a standalone Turf window inside the host app.

## Existing capability and the current gap

`src/platforms/macos/automation.m` already handles `screenshot` with `rect` or
`selector`, optional `padding`, clipping, PNG encoding, and document/viewport
change checks. It advertises `screenshotRegion` through `info`. Request 03 covers
the driver protocol; this request complements it without changing its semantics.

Sprawl's local, vendored Cocoa embedding adapter exposes evaluation, input and
whole-view snapshots through a pane handle and callback/event queue. It does not
expose the upstream region-capture API. The experiment currently adds a small
Objective-C helper around `WKSnapshotConfiguration.rect`. That helper knows the
adapter's private owner/event-queue layout. A supported embedding API should
replace that knowledge and reuse Turf's existing capture behavior.

## Concrete use case

1. A browser page contains `horse-battery-staple` at its top right.
2. The host evaluates JavaScript through Turf to find the visible text node and
   measure its range in viewport coordinates. DOM discovery already works; no
   new text-query language is required for this request.
3. Turf captures that rectangle, with padding for the filter kernel.
4. A Lua binding creates a LÖVE image from the capture.
5. LÖVE applies a blur or pixelation shader and draws the region in its foreground
   layer above the live native browser. No browser CSS filter is involved.

The capture is sampled browser content, not direct access to WebKit's live GPU
surface. Do not describe it as zero-copy or claim a refresh rate without measuring.

## Proposed embedding contract

Provide an asynchronous pane capture operation with the same request semantics as
socket `screenshot`. Exact exported C names and binding syntax remain an API-design
choice. Clients should need only a public pane handle, not the native WKWebView,
Objective-C owner class, or implementation-specific message queue.

- Accept either `rect` or `selector`, plus optional padding. Preserve whole-view
  capture when neither is supplied. Reject incompatible or invalid arguments.
- Use top-left viewport coordinates with documented units, following the current
  driver contract. Keep logical crop dimensions separate from image pixel size.
- Return the actual clipped/rounded region, pixel width and height, effective
  scale, image format and capture/document identity alongside the image.
- Offer an in-memory result suitable for Lua FFI. Encoded PNG is sufficient for
  the first version. Raw RGBA can be a separate capability, with stride, channel
  order, color space and alpha convention explicitly stated.
- Specify buffer ownership, callback lifetime and release behavior. A Lua client
  must be able to copy/decode the image and release the native result exactly once.
  Temporary PNG files should not be mandatory for embedding.
- Reuse existing document, viewport and selector geometry checks across the async
  boundary. Return a retryable stale-capture result rather than placing old pixels
  at a newly measured location. A result is not an atomic DOM-and-render snapshot.
- Closing or navigating a pane must complete/cancel pending requests predictably,
  without delivering a result to a destroyed host object. Identify cancellation
  separately from decoding or rendering errors.
- Capture must not focus, raise, activate, scroll, resize or modify the page. Match
  the existing selector screenshot visibility behavior; no implicit scrolling.
- Document which page-native effects snapshots include. In particular, external
  host overlays and host compositing effects are outside a browser-only capture.
- Preserve current limits and error semantics. Advertise embedded capabilities
  per platform; return unsupported rather than silently capturing a larger area.

## Lua and LÖVE integration

The Lua wrapper should expose evaluation and capture through the same pane object.
Illustrative flow, not a mandated signature:

```lua
pane:capture({rect = bounds, padding = 8}, function(result, err)
  if err then return handleCaptureError(err) end
  local data = love.filesystem.newFileData(result.png, 'target.png')
  local image = love.graphics.newImage(data)
  -- Retain the region/scale with the image. Draw with a LÖVE shader on its thread.
end)
```

Keep LÖVE-specific types out of Turf's native core. The binding owns conversion to
`ImageData`/`Image`, application-thread dispatch, and disposal of superseded images.
Allow one in-flight request per target with explicit throttling or caller-managed
backpressure. Capturing unchanged text repeatedly should not be mandatory. Target
movement, resize, content changes and navigation should invalidate cached results.

## Capture boundaries

There are two different outputs:

- Browser capture: the browser's pixels, without a LÖVE effect drawn above it.
- Composed capture: browser pixels plus LÖVE background and foreground effects.

The host must assemble the composed output or capture its final native window.
Do not promise that taking a second browser snapshot will include a host-rendered
blur. A future host-composition capture API is separate from this request.

## Acceptance checks

Keep these individually runnable with local fixtures, independent setup/cleanup,
and no activation of the test window:

- Rectangle capture: returned crop and pixel dimensions match known colored areas.
- Selector capture: matches existing socket screenshot semantics and padding.
- Coordinate mapping: a high-DPI fixture verifies returned region/scale against
  the host placement, including clipped edges and nonzero viewport offsets.
- Stale document: navigation during capture produces the documented stale result.
- Stale geometry: resizing or moving a target during capture is detected.
- Lifecycle: closing during capture leaves no callback into a destroyed pane and
  no retained native image buffers.
- Focus: the frontmost application and keyboard focus remain unchanged.
- Lua decode: a capture loads into a LÖVE image with matching dimensions.
- Host effect: only the selected region receives the LÖVE shader; DOM styles stay
  unchanged. Disable the effect and the original live content remains visible.
- Capture boundary: a browser snapshot excludes the host shader; a host-composed
  capture includes it. Label both results explicitly.
- Performance: measure capture latency, allocations and host frame intervals at a
  specified region size and request rate. Keep this separate from visual checks.

Use disposable fixtures and outputs under `/tmp/`. Do not touch real browsing
sessions, valuable user files or system paths.

## Out of scope

GPU texture sharing, full browser offscreen rendering, browser-side blur CSS,
automatic redaction guarantees, cross-origin DOM access beyond the existing
protocol, and continuous video capture. A visual blur is not a security boundary;
the original DOM and browser-only captures still contain the text.

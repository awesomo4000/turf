# Feature request: driver protocol contract

## Summary

Define the part of the automation socket protocol that an external driver can
depend on, and make it complete enough to drive ordinary pages. The wire
protocol is the contract. `turfctl` is one client of it, and a driver written
in any language should work from this document alone, without linking
`turfctl` or knowing anything about Turf's page-side code.

This request adds three things to protocol version 1:

- `click` by `selector`
- a `wait` method
- same-origin iframe targeting through a `frame` parameter, plus a `frames`
  method that lists them

It also marks the work-in-progress messaging methods as experimental and
outside the driver contract.

## Motivation

Turf's automation works today, but the only written description is the README
and `turfctl --help`. A driver that wants to treat a Turf window like a browser
tab hits three gaps:

1. `click` takes viewport coordinates. Every driver ends up writing the same
   "find element, scroll it into view, measure it, convert to points" script,
   and gets the edge cases slightly wrong.
2. There is no way to wait for a selector without polling `evaluate`.
3. `evaluate`, `click` and `screenshot` only reach the main frame. Pages that
   put their UI in an iframe can't be driven.

`info` lists `recv` and `emit` on macOS. Those belong to the page messaging
API that is still changing for another app. They stay listed, because `info`
reports what the platform implements, but the documentation has to say they
are not something a driver should build on yet.

## Principles

- **The wire protocol is the contract.** This spec plus the README's "Socket
  protocol, version 1" section define behavior. `turfctl` follows them; it does
  not define them. If the two disagree, the protocol wins and `turfctl` gets a
  bug.
- **Drivers see only the socket.** A driver must not depend on `window.turf`,
  injected script names, content world names, default socket paths, or how a
  platform implements input. Those can change in any release.
- **Negotiate with `info`.** A driver keeps a list of methods it needs and
  checks it against `info.methods`. Parameter-level features use keys in
  `info.capabilities`. A driver ignores methods and keys it doesn't know.
- **Additive changes keep `protocolVersion: 1`.** New methods, new optional
  parameters, new result fields and new capability keys are additive. Removing
  or renaming any of those, or changing an existing method's meaning, bumps the
  version.

## Driver method set

These methods form the driver contract. Each platform lists the ones it
supports in `info.methods`.

| Method | Status |
| --- | --- |
| `info` | Exists |
| `navigate` | Exists |
| `evaluate` | Exists; gains `frame` |
| `screenshot` | Exists; gains `frame` |
| `click` | Exists; gains `selector` and `frame` |
| `key` | Exists |
| `typeText` | Exists |
| `resize` | Exists |
| `show` | Exists |
| `close` | Exists |
| `wait` | New |
| `frames` | New |

`diagnostics`, `screens` and `move` stay advertised. They are stable, but a
driver doesn't need them to drive a page.

## Experimental methods

`info` keeps reporting what each platform implements. Today macOS lists `recv`
and `emit` with the `emit` and `publish` capability keys, and Linux and Windows
don't, because messaging isn't ported there yet. No code changes for this.

The protocol reference marks `recv` and `emit` as experimental and outside the
driver contract. Their parameters and results may change without a version
bump until the messaging API settles. A driver ignores them like any other
method it doesn't use.

## New capability keys

| Key | Value | Meaning |
| --- | --- | --- |
| `clickSelector` | `true` | `click` accepts `selector` |
| `wait` | `true` | `wait` is available. Same information as `methods`, kept for symmetry with `clickSelector` |
| `frames` | `"same-origin"` | `frame` parameters and the `frames` method work for same-origin iframes |

A platform that lacks a feature omits its key. Drivers treat a missing key as
unsupported.

## `click` by selector

```json
{"method":"click","params":{"selector":"#save"}}
{"method":"click","params":{"selector":"button.ok","frame":["iframe#dialog"],"modifiers":["shift"]}}
```

- `selector` and `x`/`y` are mutually exclusive. Both, or neither, returns
  `-32602`.
- Turf resolves the first match, scrolls it into view with
  `scrollIntoView({block: "center", inline: "center"})`, and measures it.
- The click point is the center of the element's first client rect that
  intersects the viewport, clipped to the viewport. Coordinates come out in
  `info.viewport` points, the same units as `x`/`y`.
- Turf dispatches the click through the same native path as a coordinate
  click. The `selector` form doesn't call DOM `.click()`.
- Where the platform supports it, measurement runs in an isolated script world,
  the same way selector screenshots do, so page scripts can't intercept it.
- Result: `{"x": 120, "y": 48, "selector": "#save"}`, the point Turf clicked.

Errors:

| Code | `data.kind` | When |
| --- | --- | --- |
| `-32602` | | Invalid selector syntax, or both or neither of `selector` and `x`/`y` |
| `-32004` | `no_match` | No element matches |
| `-32004` | `not_visible` | The element has no client rect inside the viewport after scrolling |
| `-32004` | | The window is hidden, as for coordinate clicks today |

The click hits whatever is on top at that point. If another element covers the
target, the covering element gets the click. Turf doesn't check for this. A
driver that cares can call `document.elementFromPoint` through `evaluate`.

## `wait`

```json
{"method":"wait","params":{"selector":"#results li","timeoutMs":5000}}
{"method":"wait","params":{"selector":".spinner","gone":true}}
```

| Parameter | Default | Meaning |
| --- | --- | --- |
| `selector` | required | CSS selector |
| `gone` | `false` | Wait until no element matches, instead of until one does |
| `timeoutMs` | `5000` | 1 to 30000 |
| `frame` | main frame | Frame path, see below |

- Turf checks immediately, then uses a `MutationObserver` on the document,
  watching subtree, child list and attributes. It doesn't poll.
- Presence means `querySelector` returns an element. Visibility doesn't count.
  A driver that needs visibility can wait for presence and then check with
  `evaluate`.
- A navigation during the wait ends it with `-32004` and kind
  `navigation`.
- Result: `{"matched": true, "elapsedMs": 132}`.
- On timeout: `-32001`, kind `timeout`, `mayStillRun: false`. A wait has no
  side effects, so retrying is safe.
- `timeoutMs` has to stay below the caller's own request deadline. `turfctl`
  uses 35 seconds by default, so the 30 second cap leaves room.

## Frames

A frame path is an array of CSS selectors. The first selector runs in the main
document and must match an `iframe` or `frame` element. Each later selector
runs inside the document of the frame before it.

```json
"frame": ["iframe#editor"]
"frame": ["iframe#editor", "iframe.preview"]
```

Omitting `frame`, or passing `[]`, means the main frame.

`evaluate`, `click` (selector form only), `screenshot` (selector form only)
and `wait` accept `frame`.

- **Same-origin only.** Turf reaches each frame through `contentDocument`. If a
  frame on the path is cross-origin, the request fails with `-32004` and kind
  `cross_origin_frame`, and `data.index` names the failing step.
- **Missing frame.** `-32004`, kind `no_frame`, with `data.index`.
- **`evaluate` in a frame** runs the expression as a global script in that
  frame's window, using indirect `eval` on the frame's window. Promise
  awaiting, serialization and errors behave as they do in the main frame.
  `data.context` in errors becomes `"frame"`.
- **Coordinates.** `click` and `screenshot` convert the element's rect into
  main-viewport points. The conversion adds each iframe's border and padding
  offsets on the way up. If an ancestor frame clips the element out of view,
  `click` returns `not_visible` and `screenshot` returns its existing
  no-visible-area error.

### `frames`

```json
{"method":"frames","params":{}}
```

Result:

```json
{"frames":[
  {"path":[],"url":"https://app.test/","title":"App","sameOrigin":true},
  {"path":["iframe#editor"],"url":"https://app.test/editor","title":"Editor","sameOrigin":true},
  {"path":["iframe[name=\"ads\"]"],"url":null,"title":null,"sameOrigin":false}
]}
```

- The list is depth-first, in document order, and includes the main frame.
- Turf builds each path step from the element's `id` if it has one, otherwise
  `name`, otherwise `:nth-of-type`. Any path it returns works as a `frame`
  parameter until the DOM changes.
- Turf lists cross-origin frames so a driver can see them, but doesn't descend
  into them. `url` and `title` are `null`, because it can't read them.

## Launch and readiness

No new flags. The contract for a driver that launches Turf itself:

1. Create a private directory and pick a socket path inside it, or a unique
   pipe name on Windows.
2. Start `turf --automation-socket PATH`, adding `--no-focus` or
   `--start-hidden` as needed.
3. Retry connecting until it succeeds or the driver's own startup timeout runs
   out.
4. Call `info` and check `protocolVersion`, the required methods and the
   capability keys.
5. Call `navigate` and wait for it to return before driving the page.
   `navigate` returns after the load finishes, so no separate readiness check
   is needed.

The README documents this sequence.

## Documentation

- Move the protocol reference out of the README into
  `specs/automation-protocol.md`. It holds: transport, framing, every method's
  parameters, results, errors and limits, the error code table, capability
  keys, versioning rules, and the driver method set. The README links to it
  and keeps the `turfctl` examples.
- `turfctl --help` gains `wait`, `frames`, `click` by selector and the `frame`
  parameter, and stops listing `recv`, `emit` and `listen` in the main method
  list. They move to an "Experimental" block.
- The README's automation section currently mentions a specific outside
  client by name. Replace that with generic wording about external drivers.

## Tests

Conformance tests talk to the socket directly with raw JSON-RPC lines. They
don't go through `turfctl`, so a `turfctl` bug can't hide a protocol break.
They run on every platform against local fixture pages.

- `info` lists every method in the driver set that the platform supports.
- `click` with `selector` on an element below the fold scrolls it into view,
  and a page-side listener sees a trusted click at the returned point.
- `click` with both `selector` and `x` returns `-32602`. A missing element
  returns `no_match`. An element with `display: none` returns `not_visible`.
- `wait` for an element that a timer adds after 200 ms returns `matched` with
  `elapsedMs` at least 200. `wait` with `gone` sees a removal. `wait` on a
  selector that never appears times out with `mayStillRun: false`.
- A navigation during `wait` returns kind `navigation`.
- `frames` on a fixture with two nested same-origin iframes and one
  cross-origin iframe returns four entries. The cross-origin entry has
  `sameOrigin: false` and null `url` and `title`.
- `evaluate` with `["iframe#a", "iframe#b"]` returns the inner document's
  title. A path through the cross-origin frame returns `cross_origin_frame`
  with the right `index`.
- `click` by selector inside a nested iframe hits the element. The fixture
  gives the iframes borders and padding so offset bugs show up.
- `screenshot` by selector inside an iframe returns a region in main-viewport
  points.
- Unknown methods still return `-32601`. Unknown parameters on existing methods
  are ignored, as today.

## Out of scope

- Emulating the Chrome DevTools Protocol, or any other browser protocol.
- Object handles. Results stay JSON values.
- Cross-origin iframes.
- Several windows or tabs per Turf process. One process is one page; a driver
  that wants several pages starts several processes.
- Discovery of running Turf instances. The launcher picks the socket path and
  already knows it.
- Visibility-aware waiting, drag, right-click and held keys.
- Adding the page messaging methods to the driver set.

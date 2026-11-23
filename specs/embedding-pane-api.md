# Host-owned panes, initial macOS API

Updated 11/23/2026. This is the initial foundation for work item
[10-02](feature-requests/10-02-embed-pane-lifecycle.md), not the complete zoom or
capture API. It has not yet replaced the downstream embedding adapter.

## Build and consume

`zig build pane` installs `zig-out/lib/libturf-pane.dylib` and
`zig-out/include/turf_pane.h`. The shared library depends on system Cocoa/WebKit;
it does not initialize NSApplication or install an app delegate, menu, Dock icon,
automation socket, or application run loop.

C/FFI hosts load the library and use the installed header. Configure the host's
runtime library search path when bundling it. Zig hosts importing the existing
`turf` module use `turf.pane.Pane`; `turf.pane.supported` is currently true only on
macOS. The wrapper returns Unsupported on other platforms. There is no Linux or
Windows pane artifact yet. The portable Window API is unchanged.

This is not ABI-compatible with the downstream experimental `cocoa_embed.h`.
Update bindings against the installed header; do not substitute this dylib under
old FFI declarations.

The C ABI version is 1. The API is new and still under development; consumers
should pin a Turf revision and check `turf_pane_abi_version` before using it.
The Zig wrapper and C ABI share the native implementation. The C/Zig fixture
checks struct sizes and exercises returned event fields through both languages.

## Host ownership and attachment

The host creates NSApplication, owns its NSWindow and a dedicated parent NSView,
and runs the AppKit/main dispatch loop. Pass that parent view to create. Turf
owns its WKWebView, ephemeral data store, delegate, and request/event state.
Two panes have independent documents, queues, and lifetimes.

The pane starts hidden. No operation activates the application, orders a window,
or changes its delegate or menus. Showing the host window is a host decision.
`set_visible` only changes the browser view's hidden state. Host physical input
and native WebKit responder behavior remain in effect. Hiding/detaching/closing a
pane clears a responder inside it without choosing a new host control.

Coordinates are top-left logical points relative to the parent bounds. Rectangles
must be finite, have width/height in 1..8192, and absolute x/y at most 10,000,000.
The parent may be flipped or unflipped. Detach preserves the browser document;
attach reparents it and applies a new rectangle. Host resizing does not implicitly
resize the pane. Call set_rect with the new geometry. Use a dedicated container
to control z-order relative to host overlays.

Keep the parent alive while attached. Close or detach panes before destroying the
host container/window. Do not release or modify Turf's private native views.

## Threading, results, and wakeups

All handle APIs require the main thread and return WrongThread before accessing
a handle when called elsewhere. The ABI version query is thread-independent.
Handles must be live; arbitrary pointers and use after destroy are caller errors.

The optional wake callback runs asynchronously on the main dispatch queue when
events become available. It is coalesced, not one callback per event. Drain poll
until empty. Hosts must service their main loop even when their own renderer is
idle. The callback may poll, close, or destroy the pane. Its context remains
host-owned and must stay valid until destroy returns. Turf never invokes it after
destroy returns. Callback availability is not a presentation acknowledgment.

Poll returns text borrowed until the next successful poll or destroy. Copy it
before retaining it or dispatching it to another thread. Empty polls do not
invalidate the last text. Evaluation results are JSON values encoded once;
JavaScript/native error text is UTF-8, identified by the event status.

Evaluation IDs must be nonzero and unique until consumed. Up to 32 accepted but
unconsumed evaluation requests are retained. A separate 32-operation native
in-flight limit remains occupied until WebKit completes, even if a timeout or
cancelled result has already been consumed. Busy is synchronous and creates no
result. Accepted requests produce one terminal result unless the host explicitly
destroys the handle and discards unread results. Cancellation and timeout end
result ownership; they do not stop arbitrary JavaScript side effects. Cancelling
a request whose terminal result is already queued leaves that result unchanged.

Input and encoded evaluation output are limited to 1 MiB each, and timeouts to
1..30000 ms. Native WebKit evaluation does not promise to await returned promises.
Serialization may use transient memory before the output limit is checked; this
is a retained-result bound, not a WebContent memory ceiling.

Lifecycle notices have their own 64-entry queue, each limited to 1 MiB. Overflow
drops the oldest lifecycle notice and increments lost_events. Evaluation results
are never evicted to make room for notices. Poll returns request results before
lifecycle notices, so it is not a global chronological event stream.

## Navigation and shutdown

Host HTML/URL loads and native provisional navigation invalidate pending
requests. Document IDs are monotonic generations, not a count of navigations.
A host load and its later native start can each advance the generation. Loaded
means the native navigation finished, not that the application is ready or that
pixels were presented. Navigation failures and WebContent termination are separate
notices. Recovery/reloading is the host's choice. Termination advances the document
generation and finishes outstanding requests with PROCESS_ERROR. A WebKit
evaluation callback can arrive first with RESULT_ERROR or NATIVE_ERROR; that
already-terminal result is preserved. Use the PROCESS_TERMINATED notice to
identify process loss rather than relying on evaluation error ordering.

The first URL API accepts http, https, and about. File-read scopes and a configurable
navigation policy are future work. HTML uses no file base URL. JavaScript dialogs
are dismissed without opening a host modal loop: alert completes, confirm returns
false, prompt returns null. Downloads/new-window UI are not implemented here.

Close is idempotent. It cancels pending results, removes the view and delegates,
and leaves results available to poll. Destroy closes, discards unread events,
releases native ownership, disables wake callbacks, and invalidates the handle.
After destroy returns the host may free callback context. Late WebKit completions
use weak ownership and cannot call that context.

## Verification and remaining gates

Build with `zig build test-pane-build`; run `zig-out/bin/pane-lifecycle` in a macOS
GUI session. The current fixture keeps the host window hidden and checks two
panes, C/Zig ABI use, main-loop notifications without input, result/error handling,
queue bounds, cancellation, stale results, detach/attach, wrong-thread rejection,
close/destroy, repeated creation, and unchanged foreground application.

The macOS verification round passed on 11/23/2026 with Zig 0.17.0, Apple Clang
21.0.0, macOS 27.2.1 arm64, and WebKit 22625.2.8.11.9. The separate native
suite runs both ordinary and AddressSanitizer/UndefinedBehaviorSanitizer builds:

```sh
TURF_TEST_SCREEN='your display name' python3 tests/pane_macos.py --sanitizers
TURF_TEST_SCREEN='your display name' python3 tests/embedder_lifecycle_macos.py
```

- Visible input checks native keys and select arrows, trusted composition events,
  Japanese marked-text updates/commit, Unicode replacement, contenteditable,
  two-pane input isolation, and detach/close during composition. It drives the
  native text-input client without activating the app. Physical keyboard input,
  input-source switching, and third-party IME candidate panels are not covered by
  the automated suite. See the interactive check below.
- The crash check waits for JavaScript to start, then kills only the fixture's
  verified WebContent PID. It requires one terminal failure, a termination notice,
  and successful explicit reload with a newer document generation. Test-only PID
  introspection is not part of the shipped API.
- Allocation checks run 36 loaded create/destroy cycles and 576 evaluations,
  alternating pending work with completed but unread 64 KiB results. Weak references
  verify that every pane owner, view, and request is released after each cycle.
  Host malloc usage grew 300,592 bytes after warm-up, below the 16 MiB gate.
  Host physical footprint rose from 31,556,712 to 37,782,632 bytes. These measurements
  exclude WebContent subprocesses. Sanitizer runs check ownership and memory errors;
  their allocator/quarantine growth is not compared against the native malloc gate.
- Consumed cancellations still occupy native in-flight slots until WebKit completes.
  The test caught and fixed a missing counter increment in this limit.
- Both variants passed without sanitizer findings, app activation, or a key-window
  transition. The existing C/Zig fixture, hidden/visible standalone embedder cleanup,
  Zig tests, full build, and independent macOS package consumer also passed.

The runner retains per-stage logs, toolchain metadata, and report.json under a
printed temporary directory. This establishes the macOS checks above, not an
exhaustive leak proof or every IME implementation. Linux/Windows pane feasibility
and runtime verification remain deferred, so work item 10-02 stays in progress.

Direct capture, transforms, render-detail transactions, scroll scopes, and held
frames are subsequent work items. No private WebKit API is used by this pane API.

Verified commands on macOS with Zig 0.17.0:

```sh
zig build pane test-pane-build test test-embedder-build
./zig-out/bin/pane-lifecycle
python3 tests/package_export.py --zig /path/to/zig
python3 tests/package_export.py --zig /path/to/zig --target x86_64-windows
```

The same C fixture also passed when compiled by Apple Clang against the installed
shared library, independently of the Zig wrapper. One run observed a changed
foreground application; a repeat passed. The fixture now records activation
notifications as well as initial/final foreground IDs for future diagnosis. This
observation is not attributed to user input or Turf without that evidence.

### Interactive Japanese IME check, 11/23/2026

A user exercised the installed Apple Japanese Romaji input method in both panes
and reported that candidate menus appeared and conversions worked. The fixture
recorded 265 trusted DOM events, including composition start/update/end in input
and contenteditable controls. Candidate cycling produced hiragana, katakana,
Latin, and kanji alternatives. Final left-pane text was `hello 日本語` in the
input and `abc` in contenteditable; the right input contained `日本語`.
This supports physical typing, conversion, and return to Latin input. Input-source
selection itself was not instrumented, and candidate geometry/dismissal was not
independently measured. Third-party IMEs remain untested.

The first interactive host did not accept keyboard focus. Giving this test mode
NSApplicationActivationPolicyRegular and calling finishLaunching fixed it.
This was a test-host setup change, not a change to the embedded pane API. Hosts
remain responsible for application activation and their native event loop.

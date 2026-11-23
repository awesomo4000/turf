# Public Zig package export

Status: Complete. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/00-feature-requests.md. Delivered in commit 9a0264a.

Dependencies: None.

## Contract and scope

Export `dependency.module("turf")` with native bridge compilation and link dependencies. Keep `turfctl` independent of GUI dependencies. Expose the Windows loader through `namedLazyPath("webview2-loader")`; consumers install it beside their executable. Keep standalone branding out of the window module.

## Implementation checkpoints

1. Build a separate consumer with no private imports or manually compiled native bridge.
2. Build from only the package manifest files, rather than relying on the repository checkout.
3. Exercise native startup, evaluation, unfocused show, regional capture, navigation, and shutdown.

## Acceptance and verification

- `tests/package_export.py` passes on macOS, Linux, and Windows; Windows cross-build also passed.
- `tests/package_runtime.py` passes on Linux/Xvfb and the Windows desktop; macOS consumer runtime and lifecycle checks passed.
- Full native builds and Zig unit tests passed on all three platforms. Preserve these checks when changing package wiring.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Arbitrary host pane attachment and a foreign-language ABI are separate work.

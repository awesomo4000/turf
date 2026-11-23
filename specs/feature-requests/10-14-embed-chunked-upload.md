# Bounded chunked upload

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

x/ghostty-turf-agent-comments.md and the existing upload-alongside-grab TODO.

Dependencies: Existing evaluate/grab contracts; independent of pane attachment and JSONL input.

## Contract and scope

Provide a bounded upload path for data larger than one request without increasing the global request cap. Design transfer creation, chunk offsets, finalization, cancellation, and result ownership. Bind transfer identity to a session/document and define what navigation invalidates.

Specify accepted data types and delivery targets before implementation. Use data-safe encoding; never interpolate raw payload as JavaScript source. Bound per-transfer and aggregate staged bytes and release abandoned transfers.

## Implementation checkpoints

1. Write transfer state/error/limit contracts and lifecycle tests.
2. Implement reusable Zig client transfer support and native/page staging as required.
3. Expose CLI file/stdin input with useful progress/errors while keeping machine-readable output stable.

## Acceptance and verification

- Exact boundaries, empty payload, Unicode/binary round-trip, offset gaps/overlaps, duplicates, and invalid encodings.
- Disconnect, timeout, explicit cancel, navigation, and shutdown clean staged resources.
- Multiple transfers cannot exceed aggregate quotas or access each other's data.
- A large transfer and slow reader do not monopolize independent control operations.
- Fuzz offsets and lifecycle sequences with disposable payloads under temporary directories.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Filesystem writes outside explicit destinations, arbitrary execution, resumability across sessions, and changing grab semantics.

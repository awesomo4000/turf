# Bounded JSONL message input

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Emit request](01-emit-function.md), subsequent messaging feedback, and the existing streaming TODO.

Dependencies: Build on one-shot emit. A first macOS implementation can precede [messaging parity](10-12-embed-messaging-parity.md); other backends must advertise support honestly.

## Contract and scope

Let a process pipe one JSON value per line into page updates through turfctl. Specify topic selection, maximum line size, malformed-line policy, acknowledgments/output, EOF, signal handling, and downstream disconnect behavior.

Apply bounded backpressure. Preserve order by default; make latest-only coalescing explicit and limit it to callers choosing state replacement semantics. Never silently drop event records. Document controlled iframe forwarding separately from the main-frame delivery contract.

## Implementation checkpoints

1. Set CLI/library framing and error behavior with a small producer/consumer fixture.
2. Implement bounded parsing and delivery using the existing safe JSON transfer path.
3. Add optional coalescing only after lossless/default behavior and its limits are verified.

## Acceptance and verification

- Fragmented reads, multiple lines per read, CRLF, Unicode, empty/invalid lines, oversize records, and EOF without final newline.
- Slow page handlers and a fast producer stay within stated buffers and exert observable backpressure.
- Verify default ordering and explicit coalescing/loss accounting.
- Interrupt, disconnect, navigation, and page close produce useful exit/error behavior without automatic duplicate delivery.
- A realtime chart fixture updates through public APIs without requiring the producer to generate JavaScript.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Bulk binary uploads, automatic execution of received strings, exactly-once delivery, and handler RPC replies.

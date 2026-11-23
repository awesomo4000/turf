# Host navigation policy

Status: Planned. Updated 11/22/2026.

[Backlog and shared verification rules](10-embedding-backlog.md)

## Source and dependencies

[Original navigation request](00-turf-navpolicy-feature-request.md). This work item refines its implementation contract.

Dependencies: No pane API dependency; implement against the existing Window API first.

## Contract and scope

Add an optional synchronous main-thread callback with allow, deny, and handled decisions. Leave behavior unchanged when unset. Call embedder-originated loads `host`, not `initial`. Treat browser causes as best-effort metadata and keep unknown causes explicit. Track automation origin through asynchronous native callbacks, not a flag scoped to the load call.

Specify redirect chains, subframes, new-window requests, borrowed URL lifetime, and callback reentrancy before implementation. A handled result means the host accepted responsibility, not that a replacement page rendered. Choose a refusal error compatible with the existing error table.

## Implementation checkpoints

1. Write the decision/result contract and a minimal host fixture.
2. Implement macOS policy hooks and correlate automation requests with navigation identity.
3. Run no-policy compatibility tests, then port the verified contract to Linux and Windows.

## Acceptance and verification

- Denied automation navigation preserves page globals and messaging and returns a specific refusal.
- Handled navigation preserves the current page and reports accepted handling without waiting for a nonexistent load.
- Test host loads, links, scripts, redirects, subframes, reloads, new-window requests, and safe file drops.
- Exercise nested host loads from callbacks, close during policy handling, and repeated navigations; each native decision completes once.
- Run existing navigation suites with the callback unset.

Record the exact commands, platform/toolchain versions, results, and untested
cases when completing this item. Apply the shared verification rules in the
backlog; a passing compile alone is not native runtime verification.

## Out of scope

Application-specific URL policies and automatic iframe routing stay in the host.

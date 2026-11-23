// SPDX-License-Identifier: MPL-2.0
#ifndef TURF_PANE_H
#define TURF_PANE_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// ABI 1, macOS only. Host owns NSApplication, NSWindow, parent NSView and loop.
// All calls, including poll/close/destroy, require the main thread.
typedef struct TurfPane TurfPane;
enum {
  TURF_PANE_OK = 0,
  TURF_PANE_INVALID = 1,
  TURF_PANE_WRONG_THREAD = 2,
  TURF_PANE_CLOSED = 3,
  TURF_PANE_BUSY = 4,
  TURF_PANE_UNSUPPORTED = 5
};
enum {
  TURF_PANE_LOADED = 1,
  TURF_PANE_NAVIGATION_FAILED = 2,
  TURF_PANE_PROCESS_TERMINATED = 3,
  TURF_PANE_EVALUATED = 4
};
enum {
  TURF_PANE_SUCCESS = 0,
  TURF_PANE_CANCELLED = 1,
  TURF_PANE_STALE = 2,
  TURF_PANE_SCRIPT_ERROR = 3,
  TURF_PANE_RESULT_ERROR = 4,
  TURF_PANE_TIMEOUT = 5,
  TURF_PANE_PROCESS_ERROR = 6,
  TURF_PANE_NATIVE_ERROR = 7
};
typedef struct TurfPaneRect {
  double x, y, width, height;
} TurfPaneRect;
typedef struct TurfPaneEvent {
  uint32_t kind, status;
  uint64_t request_id, document_id;
  const char *text; // UTF-8, borrowed until next successful poll or destroy.
} TurfPaneEvent;
// Coalesced main-thread notification that events are available. May poll/close/
// destroy the pane. No callback occurs after destroy returns. Never called
// inline by an API call. Context must remain alive until destroy returns.
typedef void (*TurfPaneWake)(void *context);
uint32_t turf_pane_abi_version(void);
// parent is NSView*. Pane starts hidden, uses ephemeral storage, does not
// activate or change application delegates/menus. Returns no pane on invalid
// input.
int turf_pane_create(void *parent, TurfPaneRect rect, TurfPaneWake wake,
                     void *context, TurfPane **out);
int turf_pane_attach(TurfPane *, void *parent, TurfPaneRect);
int turf_pane_detach(TurfPane *);
int turf_pane_set_rect(TurfPane *, TurfPaneRect); // top-left parent points
int turf_pane_set_visible(TurfPane *, int visible);
int turf_pane_load_html(TurfPane *, const char *html);
int turf_pane_load_url(TurfPane *, const char *url); // http, https, about
// Synchronous JS evaluation, no promise-await guarantee. IDs must be nonzero
// and unique until their completion is polled. 32 accepted/unconsumed requests
// maximum, also 32 native evaluations in flight even after cancellation, 1 MiB
// UTF-8 input/result limit, deadline 1..30000 ms. No mutation retry.
int turf_pane_evaluate(TurfPane *, uint64_t id, const char *js,
                       uint32_t timeout_ms);
int turf_pane_cancel(TurfPane *,
                     uint64_t id); // cancels result ownership, not JS
// has_event=0 when empty. Request results never silently dropped. Lifecycle
// notices have a separate 64-entry bounded queue; lost notices are counted.
int turf_pane_poll(TurfPane *, TurfPaneEvent *out, int *has_event);
int turf_pane_lost_events(TurfPane *, uint64_t *out);
// close cancels requests and detaches; results remain pollable. Idempotent.
// destroy also discards unread events and invalidates the handle. Do not reuse
// it.
int turf_pane_close(TurfPane *);
int turf_pane_destroy(TurfPane *);
#ifdef __cplusplus
}
#endif
#endif

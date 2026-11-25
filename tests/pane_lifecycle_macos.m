// SPDX-License-Identifier: MPL-2.0
#include "../include/turf_pane.h"
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <math.h>
#include <string.h>

#ifdef TURF_PANE_ZIG_TEST
extern int TestZigPane(void *parent, size_t rectSize, size_t eventSize,
                       size_t imageSize);
extern int TestZigCapture(TurfPane *pane, uint64_t id);
#endif
static int wakes = 0;
static void wake(void *context) { (*(int *)context)++; }
typedef struct {
  TurfPane *pane;
  int calls;
} DestroyContext;
static void destroyOnWake(void *context) {
  DestroyContext *c = context;
  c->calls++;
  assert(turf_pane_destroy(c->pane) == 0);
  c->pane = NULL;
}
static TurfPaneEvent event;
static BOOL next(TurfPane *p, uint32_t kind, uint64_t ident, double seconds) {
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
  do {
    int has = 0;
    while (turf_pane_poll(p, &event, &has) == 0 && has) {
      if (event.kind == kind && event.request_id == ident)
        return YES;
    }
    [[NSRunLoop currentRunLoop]
           runMode:NSDefaultRunLoopMode
        beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
  } while (deadline.timeIntervalSinceNow > 0);
  return NO;
}
static void evaluate(TurfPane *p, uint64_t id, const char *source,
                     const char *expected) {
  assert(turf_pane_evaluate(p, id, source, 3000) == 0);
  assert(next(p, TURF_PANE_EVALUATED, id, 5));
  assert(event.status == 0);
  if (strcmp(event.text, expected)) {
    fprintf(stderr, "expected %s, got %s\n", expected, event.text);
    abort();
  }
}
int TestPaneLifecycle(void) {
  @autoreleasepool {
    pid_t foreground =
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    __block BOOL activatedSelf = NO;
    NSMutableArray *activations = [NSMutableArray new];
    id focusObserver = [NSWorkspace.sharedWorkspace.notificationCenter
        addObserverForName:NSWorkspaceDidActivateApplicationNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
                  NSRunningApplication *active =
                      note.userInfo[NSWorkspaceApplicationKey];
                  if (active.processIdentifier == getpid())
                    activatedSelf = YES;
                  [activations
                      addObject:[NSString
                                    stringWithFormat:@"%d:%@",
                                                     active.processIdentifier,
                                                     active.localizedName]];
                }];
    NSApplication *app = [NSApplication sharedApplication];
    id delegate = app.delegate;
    NSMenu *menu = app.mainMenu;
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 400)
                                    styleMask:NSWindowStyleMaskTitled
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    NSView *parent = window.contentView;
    assert(turf_pane_abi_version() == 1);
#ifdef TURF_PANE_ZIG_TEST
    assert(TestZigPane((__bridge void *)parent, sizeof(TurfPaneRect),
                       sizeof(TurfPaneEvent), sizeof(TurfPaneImage)) == 0);
#endif
    TurfPane *pane = NULL, *second = NULL;
    TurfPaneRect rect = {5, 10, 300, 200};
    assert(turf_pane_create((__bridge void *)parent, rect, wake, &wakes,
                            &pane) == 0);
    assert(turf_pane_create((__bridge void *)parent,
                            (TurfPaneRect){310, 10, 300, 200}, NULL, NULL,
                            &second) == 0);
    assert(parent.subviews.count == 2);
    assert(turf_pane_set_rect(pane, (TurfPaneRect){0, 0, NAN, 100}) ==
           TURF_PANE_INVALID);
    assert(turf_pane_load_url(pane, "file:///tmp/not-used") ==
           TURF_PANE_INVALID);
    assert(turf_pane_load_html(pane,
                               "<title>one</title><input value='alpha'>") == 0);
    assert(turf_pane_load_html(second, "<title>two</title>") == 0);
    assert(next(pane, TURF_PANE_LOADED, 0, 15));
    assert(next(second, TURF_PANE_LOADED, 0, 15));
    assert(turf_pane_capture(pane, 90, "{}", 5000) == 0);
    assert(next(pane, TURF_PANE_CAPTURED, 90, 10) && event.status == 0);
#ifdef TURF_PANE_ZIG_TEST
    assert(TestZigCapture(pane, 90) == 0);
#else
    TurfPaneImage image = {0};
    assert(turf_pane_take_capture(pane, 90, &image) == 0);
    turf_pane_image_release(&image);
#endif
    evaluate(pane, 1, "document.title", "\"one\"");
    evaluate(second, 1, "document.title", "\"two\"");
    assert(wakes > 0);
    // A host idle in its event loop receives wake without polling the pane.
    int previous = wakes;
    assert(turf_pane_evaluate(pane, 2, "42", 3000) == 0);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (wakes == previous && deadline.timeIntervalSinceNow > 0)
      [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                               beforeDate:deadline];
    assert(wakes > previous && next(pane, TURF_PANE_EVALUATED, 2, 1));
    assert(strcmp(event.text, "42") == 0);
    assert(turf_pane_evaluate(pane, 3, "throw new Error('fixture detail')",
                              3000) == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 3, 5));
    assert(event.status == TURF_PANE_SCRIPT_ERROR &&
           strstr(event.text, "fixture detail"));
    assert(turf_pane_evaluate(pane, 5, "'x'.repeat(1048577)", 3000) == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 5, 5) &&
           event.status == TURF_PANE_RESULT_ERROR);
    assert(turf_pane_evaluate(
               pane, 6,
               "(() => { const t=Date.now()+150;while(Date.now()<t){};return "
               "1; })()",
               1) == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 6, 5) &&
           event.status == TURF_PANE_TIMEOUT);
    // Cancellation is synchronous with respect to result ownership.
    assert(turf_pane_evaluate(pane, 4, "42", 3000) == 0);
    assert(turf_pane_cancel(pane, 4) == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 4, 1) &&
           event.status == TURF_PANE_CANCELLED);
    // Wait for the preceding cancelled native evaluation to complete before
    // filling the independent result-capacity test.
    evaluate(pane, 7, "true", "true");
    // Accepted results reserve capacity until consumed, with no silent drops.
    for (int i = 10; i < 42; i++)
      assert(turf_pane_evaluate(pane, i, "1", 3000) == 0);
    assert(turf_pane_evaluate(pane, 50, "1", 3000) == TURF_PANE_BUSY);
    for (int i = 10; i < 42; i++)
      assert(turf_pane_cancel(pane, i) == 0);
    for (int i = 10; i < 42; i++)
      assert(next(pane, TURF_PANE_EVALUATED, i, 1) &&
             event.status == TURF_PANE_CANCELLED);
    // Consuming cancelled results does not bypass the native in-flight limit.
    int accepted = TURF_PANE_BUSY;
    NSDate *drainDeadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (accepted == TURF_PANE_BUSY &&
           drainDeadline.timeIntervalSinceNow > 0) {
      [[NSRunLoop currentRunLoop]
             runMode:NSDefaultRunLoopMode
          beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
      accepted = turf_pane_evaluate(pane, 60, "1", 3000);
    }
    assert(accepted == 0);
    assert(turf_pane_load_html(pane, "<title>new document</title>") == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 60, 1) &&
           event.status == TURF_PANE_STALE);
    assert(next(pane, TURF_PANE_LOADED, 0, 10));
    assert(turf_pane_load_url(pane, "http://127.0.0.1:0/") == 0);
    assert(next(pane, TURF_PANE_NAVIGATION_FAILED, 0, 10));
    assert(turf_pane_load_html(pane, "<title>new document</title>") == 0);
    assert(next(pane, TURF_PANE_LOADED, 0, 10));
    assert(turf_pane_detach(pane) == 0 && parent.subviews.count == 1);
    assert(turf_pane_set_rect(pane, rect) == TURF_PANE_INVALID);
    assert(turf_pane_attach(pane, (__bridge void *)parent, rect) == 0 &&
           parent.subviews.count == 2);
    evaluate(pane, 61, "document.title", "\"new document\"");
    __block int wrong = -1;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      wrong = turf_pane_close(pane);
      dispatch_semaphore_signal(done);
    });
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    assert(wrong == TURF_PANE_WRONG_THREAD);
    assert(turf_pane_evaluate(pane, 62, "1", 3000) == 0);
    assert(turf_pane_close(pane) == 0 && turf_pane_close(pane) == 0);
    assert(next(pane, TURF_PANE_EVALUATED, 62, 1) &&
           event.status == TURF_PANE_CANCELLED);
    assert(turf_pane_load_html(pane, "x") == TURF_PANE_CLOSED);
    assert(turf_pane_destroy(pane) == 0 && turf_pane_destroy(second) == 0);
    assert(parent.subviews.count == 0);
    // Late completions/notifications cannot reference the released context.
    int atDestroy = wakes;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:.3];
    while (until.timeIntervalSinceNow > 0)
      [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                               beforeDate:until];
    assert(wakes == atDestroy);
    for (int i = 0; i < 20; i++) {
      assert(turf_pane_create((__bridge void *)parent, rect, NULL, NULL,
                              &pane) == 0);
      assert(turf_pane_destroy(pane) == 0);
      assert(parent.subviews.count == 0);
    }
    DestroyContext context = {0};
    assert(turf_pane_create((__bridge void *)parent, rect, destroyOnWake,
                            &context, &context.pane) == 0);
    assert(turf_pane_load_html(context.pane,
                               "<title>destroy in callback</title>") == 0);
    NSDate *callbackDeadline = [NSDate dateWithTimeIntervalSinceNow:10];
    while (context.pane && callbackDeadline.timeIntervalSinceNow > 0)
      [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                               beforeDate:callbackDeadline];
    assert(!context.pane && context.calls == 1 && parent.subviews.count == 0);
    assert(app.delegate == delegate && app.mainMenu == menu);
    assert(!window.visible && !window.keyWindow);
    pid_t after =
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if (after != foreground)
      fprintf(stderr, "Foreground changed: before=%d after=%d test=%d app=%s\n",
              foreground, after, getpid(),
              NSWorkspace.sharedWorkspace.frontmostApplication.localizedName
                  .UTF8String);
    [NSWorkspace.sharedWorkspace.notificationCenter
        removeObserver:focusObserver];
    if (after != foreground || activatedSelf)
      NSLog(@"Activation trace: %@", activations);
    assert(after == foreground && !activatedSelf);
    [window close];
    puts("PASS: two independent panes, host loop wakeup, evaluation/errors, "
         "bounds, cancellation, navigation, detach/attach, wrong-thread "
         "rejection, close/destroy, no activation");
  }
  return 0;
}

#ifndef TURF_PANE_ZIG_TEST
int main(void) { return TestPaneLifecycle(); }
#endif

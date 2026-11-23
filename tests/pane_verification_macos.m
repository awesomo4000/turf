// SPDX-License-Identifier: MPL-2.0
// Native host tests. Private WebKit PID lookup is test-only, never shipped.
#include "../include/turf_pane.h"
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <libproc.h>
#include <mach/mach.h>
#include <malloc/malloc.h>
#import <objc/message.h>
#include <signal.h>
#include <sys/proc_info.h>

// Test-only query: modern WebKit implements async text-client state; its
// legacy synchronous hasMarkedText/markedRange methods are placeholders.
@interface NSView (PaneTestTextState)
- (void)hasMarkedTextWithCompletionHandler:(void (^)(BOOL))completion;
@end
static uint64_t ident = 1000;
static void pump(double seconds) {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
  do {
    NSEvent *event;
    while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny
                                       untilDate:NSDate.distantPast
                                          inMode:NSDefaultRunLoopMode
                                         dequeue:YES]))
      [NSApp sendEvent:event];
    [NSApp updateWindows];
    [[NSRunLoop currentRunLoop]
           runMode:NSDefaultRunLoopMode
        beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
  } while (until.timeIntervalSinceNow > 0);
}
static BOOL marked(id client) {
  if (![client
          respondsToSelector:@selector(hasMarkedTextWithCompletionHandler:)])
    return [(id<NSTextInputClient>)client hasMarkedText];
  __block BOOL done = NO, value = NO;
  [client hasMarkedTextWithCompletionHandler:^(BOOL result) {
    value = result;
    done = YES;
  }];
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!done && until.timeIntervalSinceNow > 0)
    pump(.01);
  assert(done);
  return value;
}
static NSDictionary *nextEvent(TurfPane *pane, uint32_t kind, uint64_t id,
                               double seconds) {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
  do {
    TurfPaneEvent e;
    int has = 0;
    while (turf_pane_poll(pane, &e, &has) == 0 && has) {
      if (e.kind == kind && e.request_id == id)
        return @{
          @"status" : @(e.status),
          @"document" : @(e.document_id),
          @"text" : @(e.text)
        };
    }
    pump(.01);
  } while (until.timeIntervalSinceNow > 0);
  fprintf(stderr, "Timed out waiting for event kind=%u id=%llu\n", kind,
          (unsigned long long)id);
  abort();
}
static id eval(TurfPane *p, NSString *script) {
  uint64_t id = ++ident;
  assert(turf_pane_evaluate(p, id, script.UTF8String, 5000) == 0);
  NSDictionary *e = nextEvent(p, TURF_PANE_EVALUATED, id, 8);
  if ([e[@"status"] intValue]) {
    NSLog(@"evaluation failed: %@", e);
    abort();
  }
  NSData *data = [e[@"text"] dataUsingEncoding:NSUTF8StringEncoding];
  return [NSJSONSerialization JSONObjectWithData:data
                                         options:NSJSONReadingFragmentsAllowed
                                           error:nil];
}
static void expect(TurfPane *p, NSString *script, id value) {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
  id actual = nil;
  do {
    actual = eval(p, script);
    if ([actual isEqual:value])
      return;
    pump(.01);
  } while (until.timeIntervalSinceNow > 0);
  NSLog(@"Expected %@, got %@ for %@", value, actual, script);
  abort();
}
static TurfPane *create(NSView *parent) {
  TurfPane *p = NULL;
  assert(turf_pane_create((__bridge void *)parent,
                          (TurfPaneRect){0, 0, 300, 190}, NULL, NULL, &p) == 0);
  assert(p);
  return p;
}
static void load(TurfPane *p, const char *html) {
  assert(turf_pane_load_html(p, html) == 0);
  nextEvent(p, TURF_PANE_LOADED, 0, 15);
}
static WKWebView *web(NSView *parent) {
  assert(parent.subviews.count == 1);
  assert([parent.subviews[0] isKindOfClass:WKWebView.class]);
  return (WKWebView *)parent.subviews[0];
}
static void key(NSWindow *window, NSString *characters, unsigned short code,
                NSEventModifierFlags flags) {
  for (NSNumber *type in @[ @(NSEventTypeKeyDown), @(NSEventTypeKeyUp) ]) {
    NSEvent *event =
        [NSEvent keyEventWithType:type.unsignedIntegerValue
                               location:NSZeroPoint
                          modifierFlags:flags
                              timestamp:NSProcessInfo.processInfo.systemUptime
                           windowNumber:window.windowNumber
                                context:nil
                             characters:characters
            charactersIgnoringModifiers:characters
                              isARepeat:NO
                                keyCode:code];
    if (type.unsignedIntegerValue == NSEventTypeKeyDown) {
      if (![window performKeyEquivalent:event])
        [window.firstResponder keyDown:event];
    } else
      [window.firstResponder keyUp:event];
  }
  pump(.03);
}
static id<NSTextInputClient> focus(NSWindow *window, WKWebView *view,
                                   TurfPane *p, NSString *selector) {
  assert([window makeFirstResponder:view]);
  eval(p,
       [NSString stringWithFormat:@"document.querySelector('%@').focus(); true",
                                  selector]);
  pump(.05);
  id target = window.firstResponder;
  assert([target respondsToSelector:@selector
                 (setMarkedText:selectedRange:replacementRange:)]);
  assert([target respondsToSelector:@selector(insertText:replacementRange:)]);
  return target;
}
static void input(NSWindow *window, NSView *a, NSView *b) {
  const char *html = "<input id='text'><div id='edit' "
                     "contenteditable></div><select id='list' size=3><option "
                     "selected>a</option><option>b</option><option>c</option></"
                     "select><script>window.keys=[];window.compositions=[];"
                     "document.addEventListener('keydown',e=>keys.push({key:e."
                     "key,trusted:e.isTrusted}));for(const k of "
                     "['compositionstart','compositionupdate','compositionend']"
                     ")document.addEventListener(k,e=>compositions.push({kind:"
                     "k,data:e.data,trusted:e.isTrusted}));</script>";
  TurfPane *p = create(a), *q = create(b);
  load(p, html);
  load(q, html);
  assert(turf_pane_set_visible(p, 1) == 0 && turf_pane_set_visible(q, 1) == 0);
  [window orderFront:nil];
  pump(.1);
  assert(window.visible && !window.keyWindow);
  WKWebView *v = web(a), *other = web(b);
  focus(window, v, p, @"#text");
  key(window, @"a", 0, 0);
  expect(p, @"document.querySelector('#text').value", @"a");
  expect(p, @"keys.filter(e=>e.key==='a' && e.trusted).length", @1);
  expect(q, @"document.querySelector('#text').value", @"");
  // Arrow handling must not be duplicated during key-equivalent dispatch.
  focus(window, v, p, @"#list");
  expect(p, @"document.querySelector('#list').selectedIndex", @0);
  key(window,
      [NSString stringWithFormat:@"%C", (unichar)NSDownArrowFunctionKey], 125,
      0);
  expect(p, @"document.querySelector('#list').selectedIndex", @1);
  // NSTextInputClient is the OS input-method handoff, not synthetic DOM events.
  id<NSTextInputClient> client = focus(window, v, p, @"#text");
  eval(p, @"document.querySelector('#text').value=''; compositions=[]; true");
  [client setMarkedText:@"に"
          selectedRange:NSMakeRange(1, 0)
       replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  expect(p, @"document.querySelector('#text').value", @"に");
  assert(marked(client));
  [client setMarkedText:@"日本"
          selectedRange:NSMakeRange(2, 0)
       replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  [client insertText:@"日本語" replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  assert(!marked(client));
  expect(p, @"document.querySelector('#text').value", @"日本語");
  expect(p,
         @"compositions.some(e=>e.kind==='compositionstart'&&e.trusted)&&"
         @"compositions.some(e=>e.kind==='compositionend'&&e.trusted)",
         @YES);
  // Selection replacement and composed Unicode through the native text client.
  eval(p, @"document.querySelector('#text').select(); true");
  [client insertText:@"é🦦" replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  expect(p, @"document.querySelector('#text').value", @"é🦦");
  client = focus(window, v, p, @"#edit");
  [client setMarkedText:@"仮"
          selectedRange:NSMakeRange(1, 0)
       replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  [client insertText:@"確定" replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  expect(p, @"document.querySelector('#edit').textContent", @"確定");
  // Transfer responder ownership to the other pane, then hide/detach/close it.
  client = focus(window, other, q, @"#text");
  [client insertText:@"second" replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  expect(q, @"document.querySelector('#text').value", @"second");
  expect(p, @"document.querySelector('#text').value", @"é🦦");
  assert(turf_pane_set_visible(q, 0) == 0);
  assert(window.firstResponder != (id)client);
  assert(turf_pane_set_visible(q, 1) == 0);
  client = focus(window, other, q, @"#text");
  [client setMarkedText:@"未"
          selectedRange:NSMakeRange(1, 0)
       replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  assert(turf_pane_detach(q) == 0);
  assert(window.firstResponder != (id)client);
  assert(turf_pane_attach(q, (__bridge void *)b,
                          (TurfPaneRect){0, 0, 300, 190}) == 0);
  client = focus(window, other, q, @"#text");
  assert(!marked(client));
  NSString *committed = eval(q, @"document.querySelector('#text').value");
  [client insertText:@"!" replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  expect(q, @"document.querySelector('#text').value",
         [committed stringByAppendingString:@"!"]);
  [client setMarkedText:@"終"
          selectedRange:NSMakeRange(1, 0)
       replacementRange:NSMakeRange(NSNotFound, 0)];
  pump(.05);
  assert(marked(client));
  assert(turf_pane_close(q) == 0);
  assert(window.firstResponder != (id)client);
  assert(turf_pane_destroy(q) == 0);
  assert(turf_pane_destroy(p) == 0);
  [window orderOut:nil];
  puts("PASS input: visible native keys/arrows, trusted composition events, "
       "marked-text update/commit, Unicode/selection, contenteditable, pane "
       "ownership, detach while composing");
}
// Interactive test: only physical input and the installed system IME write
// text. The host records DOM evidence; candidate-panel appearance needs
// observation.
static void manualIME(NSWindow *window, NSView *a, NSView *b) {
  const char *html =
      "<meta charset='utf-8'><style>body{font:14px system-ui;margin:12px}"
      "input,[contenteditable]{font:20px system-ui;width:95%;border:1px solid "
      "#888;"
      "min-height:28px;margin:6px 0}button{margin-top:8px}</style>"
      "<b>Physical IME test</b><input placeholder='Input field'>"
      "<div contenteditable aria-label='Editable text'></div>"
      "<button onclick='window.done=true'>Finish test</button>"
      "<script>window.events=[];window.done=false;"
      "for(const k of ['keydown','compositionstart','compositionupdate',"
      "'compositionend','input'])document.addEventListener(k,e=>events.push({"
      "type:e.type,key:e.key,data:e.data,trusted:e.isTrusted,"
      "target:e.target.tagName,time:performance.now()}));</script>";
  TurfPane *p = create(a), *q = create(b);
  load(p, html);
  load(q, html);
  assert(turf_pane_set_visible(p, 1) == 0 && turf_pane_set_visible(q, 1) == 0);
  window.title = @"Turf physical IME test";
  [window orderFront:nil];
  puts("READY: click the test window; physical input only. Evidence: "
       "/tmp/turf-pane-ime.json");
  fflush(stdout);
  NSString *expression =
      @"({input:document.querySelector('input').value,"
       "editable:document.querySelector('[contenteditable]').textContent,"
       "done:window.done,events:window.events})";
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1800];
  while (window.visible && deadline.timeIntervalSinceNow > 0) {
    NSDictionary *left = eval(p, expression), *right = eval(q, expression);
    NSData *json = [NSJSONSerialization
        dataWithJSONObject:@{@"left" : left, @"right" : right}
                   options:NSJSONWritingPrettyPrinted
                     error:nil];
    assert([json writeToFile:@"/tmp/turf-pane-ime.json" atomically:YES]);
    if ([left[@"done"] boolValue] || [right[@"done"] boolValue])
      break;
    pump(.25);
  }
  assert(turf_pane_destroy(q) == 0 && turf_pane_destroy(p) == 0);
  puts("RECORDED: review physical IME evidence and candidate-panel "
       "observations; no automatic pass claim");
}
@interface ExecutionProbe : NSObject <WKScriptMessageHandler>
@property BOOL entered;
@end
@implementation ExecutionProbe
- (void)userContentController:(WKUserContentController *)controller
      didReceiveScriptMessage:(WKScriptMessage *)message {
  (void)controller;
  assert(message.frameInfo.mainFrame);
  self.entered = [message.body isEqual:@"fixture-entered"];
}
@end
static pid_t processID(WKWebView *view) {
  SEL selector = NSSelectorFromString(@"_webProcessIdentifier");
  assert([view respondsToSelector:selector]);
  pid_t pid = ((pid_t (*)(id, SEL))objc_msgSend)(view, selector);
  char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
  struct proc_bsdinfo info = {0};
  assert(pid > 1 && pid != getpid());
  assert(proc_pidpath(pid, path, sizeof(path)) > 0);
  assert(strstr(path, "com.apple.WebKit.WebContent"));
  assert(proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info)) ==
         sizeof(info));
  assert(info.pbi_uid == getuid());
  return pid;
}
static void termination(NSView *parent) {
  TurfPane *p = create(parent);
  load(p, "<title>crash fixture</title>");
  WKWebView *view = web(parent);
  ExecutionProbe *probe = [ExecutionProbe new];
  [view.configuration.userContentController
      addScriptMessageHandler:probe
                         name:@"fixtureProbe"];
  pid_t pid = processID(view);
  uint64_t id = ++ident;
  assert(
      turf_pane_evaluate(
          p, id,
          "(() => "
          "{window.webkit.messageHandlers.fixtureProbe.postMessage('fixture-"
          "entered');let t=Date.now()+10000;while(Date.now()<t){};return 1})()",
          15000) == 0);
  NSDate *started = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!probe.entered && started.timeIntervalSinceNow > 0)
    pump(.01);
  assert(probe.entered);
  assert(processID(view) == pid);
  assert(kill(pid, SIGKILL) == 0);
  BOOL terminated = NO, finished = NO;
  uint32_t status = 0;
  uint64_t generation = 0;
  int results = 0;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:15];
  while ((!terminated || !finished) && until.timeIntervalSinceNow > 0) {
    TurfPaneEvent e;
    int has;
    while (turf_pane_poll(p, &e, &has) == 0 && has) {
      if (e.kind == TURF_PANE_PROCESS_TERMINATED) {
        terminated = YES;
        generation = e.document_id;
      }
      if (e.request_id == id) {
        finished = YES;
        status = e.status;
        results++;
      }
      assert(e.kind != TURF_PANE_LOADED);
    }
    pump(.01);
  }
  assert(terminated && finished && results == 1 &&
         (status == TURF_PANE_PROCESS_ERROR ||
          status == TURF_PANE_RESULT_ERROR ||
          status == TURF_PANE_NATIVE_ERROR));
  // The host explicitly recovers. No automatic load happened before this call.
  load(p, "<title>recovered</title>");
  expect(p, @"document.title", @"recovered");
  uint64_t after = ++ident;
  assert(turf_pane_evaluate(p, after, "true", 3000) == 0);
  NSDictionary *result = nextEvent(p, TURF_PANE_EVALUATED, after, 5);
  assert([result[@"document"] unsignedLongLongValue] > generation);
  [view.configuration.userContentController
      removeScriptMessageHandlerForName:@"fixtureProbe"];
  assert(turf_pane_destroy(p) == 0);
  puts("PASS crash: killed only the fixture WebContent PID, observed "
       "termination and pending-request failure, explicit recovery with newer "
       "document identity");
}
static size_t allocated(void) {
  malloc_statistics_t s = {0};
  malloc_zone_statistics(NULL, &s);
  return s.size_in_use;
}
static uint64_t footprint(void) {
  task_vm_info_data_t v = {0};
  mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
  assert(task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&v, &count) ==
         KERN_SUCCESS);
  return v.phys_footprint;
}
static void saturation(NSView *parent) {
  TurfPane *p = create(parent);
  load(p, "<title>capacity fixture</title>");
  uint64_t start = ident + 1;
  for (int i = 0; i < 32; i++)
    assert(turf_pane_evaluate(p, ++ident, "1", 5000) == 0);
  for (uint64_t i = start; i <= ident; i++)
    assert(turf_pane_cancel(p, i) == 0);
  int count = 0, has = 0;
  TurfPaneEvent e;
  while (turf_pane_poll(p, &e, &has) == 0 && has) {
    assert(e.status == TURF_PANE_CANCELLED);
    count++;
  }
  assert(count == 32);
  // No main-loop turn has delivered native completions. Result polling must
  // not allow an unbounded second batch into WebKit.
  assert(turf_pane_evaluate(p, ++ident, "1", 5000) == TURF_PANE_BUSY);
  assert(turf_pane_destroy(p) == 0);
  pump(.1);
  puts("PASS capacity: consumed cancellations retain native in-flight slots");
}
static void allocations(NSView *parent) {
  saturation(parent);
  NSHashTable *owners = NSHashTable.weakObjectsHashTable,
              *views = NSHashTable.weakObjectsHashTable,
              *requests = NSHashTable.weakObjectsHashTable;
  size_t baseline = 0, peak = 0;
  uint64_t baseFoot = 0, peakFoot = 0;
  for (int round = 0; round < 36; round++) {
    @autoreleasepool {
      TurfPane *p = create(parent);
      load(p, "<title>allocation fixture</title>");
      id owner = (__bridge id)p;
      [owners addObject:owner];
      [views addObject:web(parent)];
      for (int j = 0; j < 16; j++)
        assert(turf_pane_evaluate(p, ++ident, "'x'.repeat(65536)", 5000) == 0);
      // Weak references observe actual instance release, not counters in the
      // implementation.
      for (id r in [[owner valueForKey:@"requests"] allValues])
        [requests addObject:r];
      if (round % 2) {
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
        while ([[owner valueForKey:@"results"] count] != 16 &&
               deadline.timeIntervalSinceNow > 0)
          pump(.01);
        assert([[owner valueForKey:@"results"] count] == 16);
      }
      assert(turf_pane_destroy(p) == 0);
      assert(parent.subviews.count == 0);
    }
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
    do {
      @autoreleasepool {
        pump(.02);
      }
    } while ((owners.allObjects.count || views.allObjects.count ||
              requests.allObjects.count) &&
             until.timeIntervalSinceNow > 0);
    assert(owners.allObjects.count == 0 && views.allObjects.count == 0 &&
           requests.allObjects.count == 0);
    if (round == 7) {
      baseline = allocated();
      baseFoot = footprint();
    }
    if (round >= 8) {
      peak = MAX(peak, allocated());
      peakFoot = MAX(peakFoot, footprint());
    }
  }
  printf("ALLOC warm baseline=%zu peak=%zu delta=%lld; host physical footprint "
         "baseline=%llu peak=%llu\n",
         baseline, peak, (long long)peak - (long long)baseline,
         (unsigned long long)baseFoot, (unsigned long long)peakFoot);
#if !__has_feature(address_sanitizer)
  assert(peak <= baseline + 16 * 1024 * 1024);
#endif
  puts("PASS alloc: 36 loaded create/destroy cycles, 576 operations, "
       "alternating pending and unread completed results, "
       "zero retained pane/view/request instances after each cycle");
}
int main(int argc, const char **argv) {
  @autoreleasepool {
    assert(argc == 2);
    NSString *mode = @(argv[1]);
    pid_t before =
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    __block BOOL activated = NO;
    id observer = [NSWorkspace.sharedWorkspace.notificationCenter
        addObserverForName:NSWorkspaceDidActivateApplicationNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *n) {
                  if ([n.userInfo[NSWorkspaceApplicationKey]
                          processIdentifier] == getpid())
                    activated = YES;
                }];
    [NSApplication sharedApplication];
    // Command-line hosts default to a noninteractive activation policy.
    // Physical IME testing needs normal click-to-focus AppKit behavior.
    if ([mode isEqual:@"manual-ime"]) {
      assert([NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]);
      [NSApp finishLaunching];
    }
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 220)
                                    styleMask:NSWindowStyleMaskTitled
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    __block BOOL becameKey = NO;
    id keyObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:NSWindowDidBecomeKeyNotification
                    object:window
                     queue:nil
                usingBlock:^(NSNotification *n) {
                  (void)n;
                  becameKey = YES;
                }];
    NSView *a = [[NSView alloc] initWithFrame:NSMakeRect(10, 10, 300, 190)],
           *b = [[NSView alloc] initWithFrame:NSMakeRect(330, 10, 300, 190)];
    [window.contentView addSubview:a];
    [window.contentView addSubview:b];
    if ([mode isEqual:@"input"] || [mode isEqual:@"manual-ime"]) {
      const char *choice = getenv("TURF_TEST_SCREEN");
      assert(choice && *choice);
      NSScreen *selected = nil;
      for (NSScreen *screen in NSScreen.screens)
        if ([screen.localizedName
                localizedCaseInsensitiveContainsString:@(choice)]) {
          assert(!selected);
          selected = screen;
        }
      assert(selected);
      NSRect frame = selected.visibleFrame;
      [window setFrameOrigin:NSMakePoint(
                                 NSMidX(frame) - window.frame.size.width / 2,
                                 frame.origin.y + frame.size.height / 6 -
                                     window.frame.size.height / 2)];
      if ([mode isEqual:@"manual-ime"])
        manualIME(window, a, b);
      else
        input(window, a, b);
    } else if ([mode isEqual:@"crash"])
      termination(a);
    else if ([mode isEqual:@"alloc"])
      allocations(a);
    else
      abort();
    [window close];
    pump(.05);
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:observer];
    [NSNotificationCenter.defaultCenter removeObserver:keyObserver];
    if ([mode isEqual:@"manual-ime"])
      return 0;
    assert(!activated && !becameKey && !window.keyWindow);
    pid_t after =
        NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if (before != after)
      fprintf(stderr,
              "External foreground change: before=%d after=%d fixture=%d\n",
              before, after, getpid());
    assert(after != getpid());
    puts("PASS focus: fixture never activated, never became key");
  }
  return 0;
}

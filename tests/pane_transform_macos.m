// SPDX-License-Identifier: MPL-2.0
// Investigation only. Reuse the native host helpers, not a shipped API.
#define main paneVerificationMain
#include "pane_verification_macos.m"
#undef main
#include <sys/resource.h>

// Test-only WebKit async text-client query; never part of the pane ABI.
@interface NSView (ProbeTextGeometry)
- (void)firstRectForCharacterRange:(NSRange)range
                 completionHandler:(void (^)(NSRect, NSRange))completion;
@end
static NSRect textRect(id client) {
  assert([client respondsToSelector:@selector(firstRectForCharacterRange:
                                                       completionHandler:)]);
  __block BOOL done = NO;
  __block NSRect rect = NSZeroRect;
  [client firstRectForCharacterRange:NSMakeRange(0, 0)
                   completionHandler:^(NSRect r, NSRange actual) {
                     (void)actual;
                     rect = r;
                     done = YES;
                   }];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!done && deadline.timeIntervalSinceNow > 0)
    pump(.01);
  assert(done && rect.size.height > 0);
  return rect;
}
static int captureHost(NSWindow *window, NSString *path) {
  if (!getenv("TURF_PROBE_CAPTURE_HOST"))
    return -1;
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
  task.arguments = @[
    @"-x", @"-o",
    [NSString stringWithFormat:@"-l%ld", (long)window.windowNumber], path
  ];
  NSError *error = nil;
  if (![task launchAndReturnError:&error]) {
    NSLog(@"capture unavailable: %@", error);
    return -2;
  }
  // Keep servicing the host while the separate capture process runs.
  while (task.running)
    pump(.01);
  return task.terminationStatus;
}
@interface ProbeContainer : NSView
@end
@implementation ProbeContainer
- (BOOL)isFlipped {
  return YES;
}
@end
@interface ProbeButton : NSButton
@property NSUInteger presses;
@end
@implementation ProbeButton
- (void)mouseDown:(NSEvent *)event {
  (void)event;
  self.presses++;
}
@end
@interface TransformControls : NSObject
@property NSView *container;
@property BOOL finished;
@property NSUInteger index;
@end
@implementation TransformControls
- (void)changeScale:(NSButton *)sender {
  double factor = (double[]){1, .5, .75, 1.25}[(++self.index) % 4];
  self.container.frame = NSMakeRect(20.25, 30.5, 300 * factor, 190 * factor);
  self.container.bounds = NSMakeRect(0, 0, 300, 190);
  sender.title = [NSString stringWithFormat:@"Scale: %.2fx", factor];
}
- (void)finish:(id)sender {
  (void)sender;
  self.finished = YES;
}
@end
static void interactive(NSWindow *window, NSView *container, TurfPane *pane,
                        NSString *folder) {
  assert([NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]);
  [NSApp finishLaunching];
  container.frame = NSMakeRect(20.25, 30.5, 300, 190);
  container.bounds = NSMakeRect(0, 0, 300, 190);
  eval(pane, @"scrollTo(0,0); window.inputEvents=[];"
              "for(const type of "
              "['compositionstart','compositionupdate','compositionend','input'"
              ",'contextmenu'])"
              "document.addEventListener(type,e=>inputEvents.push({type,data:e."
              "data,trusted:e.isTrusted})); true");
  TransformControls *controls = [TransformControls new];
  controls.container = container;
  NSButton *scale = [NSButton buttonWithTitle:@"Scale: 1.00x"
                                       target:controls
                                       action:@selector(changeScale:)];
  scale.frame = NSMakeRect(430, 200, 220, 32);
  [window.contentView addSubview:scale];
  NSButton *finish = [NSButton buttonWithTitle:@"Finish test"
                                        target:controls
                                        action:@selector(finish:)];
  finish.frame = NSMakeRect(430, 155, 220, 32);
  [window.contentView addSubview:finish];
  NSTextField *hint =
      [NSTextField wrappingLabelWithString:
                       @"Click input, try Japanese candidates, selection and "
                       @"right-click. Change scale and repeat. Scroll with "
                       @"momentum, then leave the pointer still."];
  hint.frame = NSMakeRect(430, 40, 230, 100);
  [window.contentView addSubview:hint];
  NSMutableArray *wheels = [NSMutableArray array];
  id monitor = [NSEvent
      addLocalMonitorForEventsMatchingMask:NSEventMaskScrollWheel
                                   handler:^NSEvent *(NSEvent *e) {
                                     if (e.window == window &&
                                         wheels.count < 10000)
                                       [wheels addObject:@{
                                         @"phase" : @(e.phase),
                                         @"momentumPhase" : @(e.momentumPhase),
                                         @"dy" : @(e.scrollingDeltaY),
                                         @"time" : @(e.timestamp)
                                       }];
                                     return e;
                                   }];
  puts("READY: interactive transformed input; click the window, use Scale, "
       "then Finish test");
  fflush(stdout);
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1800];
  while (!controls.finished && window.visible &&
         deadline.timeIntervalSinceNow > 0) {
    NSDictionary *state = eval(
        pane,
        @"({value:document.querySelector('input').value,selectionStart:"
        @"document.querySelector('input').selectionStart,selectionEnd:document."
        @"querySelector('input').selectionEnd,scrollY,events:inputEvents})");
    NSData *data =
        [NSJSONSerialization dataWithJSONObject:@{
          @"page" : state,
          @"wheelEvents" : wheels,
          @"scale" : scale.title
        }
                                        options:NSJSONWritingPrettyPrinted
                                          error:nil];
    assert([data
        writeToFile:[folder stringByAppendingPathComponent:@"interactive.json"]
         atomically:YES]);
    pump(.25);
  }
  [NSEvent removeMonitor:monitor];
  puts("RECORDED interactive observations; candidate appearance requires human "
       "review");
}
static void clickAt(NSWindow *window, NSPoint location) {
  NSView *hit = [window.contentView
      hitTest:[window.contentView convertPoint:location fromView:nil]];
  assert(hit);
  for (NSNumber *kind in
       @[ @(NSEventTypeLeftMouseDown), @(NSEventTypeLeftMouseUp) ]) {
    NSEvent *event =
        [NSEvent mouseEventWithType:kind.unsignedIntegerValue
                           location:location
                      modifierFlags:0
                          timestamp:NSProcessInfo.processInfo.systemUptime
                       windowNumber:window.windowNumber
                            context:nil
                        eventNumber:1
                         clickCount:1
                           pressure:1];
    // Dispatch to AppKit's hit-tested native responder, without activating the
    // app.
    if (kind.unsignedIntegerValue == NSEventTypeLeftMouseDown)
      [hit mouseDown:event];
    else
      [hit mouseUp:event];
  }
  pump(.05);
}
static uint64_t webFootprint(WKWebView *view) {
  struct rusage_info_v4 usage = {0};
  pid_t pid = processID(view); // test-only PID lookup, no process mutation
  assert(proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&usage) == 0);
  return usage.ri_phys_footprint;
}
static NSDictionary *viewTree(NSView *view) {
  NSMutableArray *children = [NSMutableArray array];
  for (NSView *child in view.subviews)
    [children addObject:viewTree(child)];
  return @{
    @"class" : NSStringFromClass(view.class),
    @"frame" : NSStringFromRect(view.frame),
    @"bounds" : NSStringFromRect(view.bounds),
    @"hidden" : @(view.hidden),
    @"children" : children
  };
}
static NSDictionary *metrics(TurfPane *pane) {
  return eval(
      pane,
      @"({width:innerWidth,height:innerHeight,dpr:devicePixelRatio,"
       "scrollY,scrollX,visualScale:visualViewport.scale,visualWidth:"
       "visualViewport.width,"
       "boxWidth:document.querySelector('#box').getBoundingClientRect().width,"
       "clicks:window.clicks,trusted:window.trusted})");
}
static NSDictionary *snapshot(WKWebView *view, NSString *path) {
  __block BOOL done = NO;
  __block NSImage *image = nil;
  __block NSError *failure = nil;
  NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
  WKSnapshotConfiguration *config = [WKSnapshotConfiguration new];
  config.afterScreenUpdates = YES;
  [view takeSnapshotWithConfiguration:config
                    completionHandler:^(NSImage *result, NSError *error) {
                      image = result;
                      failure = error;
                      done = YES;
                    }];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
  while (!done && deadline.timeIntervalSinceNow > 0)
    pump(.01);
  assert(done && image && !failure);
  NSBitmapImageRep *bitmap =
      [NSBitmapImageRep imageRepWithData:image.TIFFRepresentation];
  assert(bitmap);
  assert([[bitmap representationUsingType:NSBitmapImageFileTypePNG
                               properties:@{}] writeToFile:path
                                                atomically:YES]);
  return @{
    @"pixelsWide" : @(bitmap.pixelsWide),
    @"pixelsHigh" : @(bitmap.pixelsHigh),
    @"elapsedMs" : @((NSProcessInfo.processInfo.systemUptime - start) * 1000)
  };
}
int main(int argc, const char **argv) {
  @autoreleasepool {
    assert(argc == 2 || (argc == 3 && strcmp(argv[2], "--interactive") == 0));
    NSString *folder = @(argv[1]);
    assert([NSFileManager.defaultManager createDirectoryAtPath:folder
                                   withIntermediateDirectories:YES
                                                    attributes:nil
                                                         error:nil]);
    [NSApplication sharedApplication];
    __block BOOL activated = NO, becameKey = NO;
    id activation = [NSWorkspace.sharedWorkspace.notificationCenter
        addObserverForName:NSWorkspaceDidActivateApplicationNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *n) {
                  if ([n.userInfo[NSWorkspaceApplicationKey]
                          processIdentifier] == getpid())
                    activated = YES;
                }];
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 700, 300)
                                    styleMask:NSWindowStyleMaskTitled
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    window.title = @"Turf public transform probe";
    id keyObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:NSWindowDidBecomeKeyNotification
                    object:window
                     queue:nil
                usingBlock:^(NSNotification *n) {
                  (void)n;
                  becameKey = YES;
                }];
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
    NSRect work = selected.visibleFrame;
    [window
        setFrameOrigin:NSMakePoint(NSMidX(work) - window.frame.size.width / 2,
                                   work.origin.y + work.size.height / 6 -
                                       window.frame.size.height / 2)];
    ProbeContainer *container =
        [[ProbeContainer alloc] initWithFrame:NSMakeRect(20, 30, 300, 190)];
    container.clipsToBounds = YES;
    [window.contentView addSubview:container];
    TurfPane *pane = create(container);
    load(pane, "<!doctype html><meta name='viewport' "
               "content='width=device-width'><style>body{margin:0;background:#"
               "def;height:2000px}#box{position:fixed;left:20px;top:20px;width:"
               "80px;height:30px;background:#e53}input{position:fixed;left:"
               "20px;top:65px;width:150px}.grid{width:50vw;height:100px;"
               "background:#3a7;margin-top:110px}</style><button "
               "id='box'>Target</button><input value='caret selection'><div "
               "class='grid'></"
               "div><script>window.clicks=0;window.trusted=true;box.onclick=e=>"
               "{clicks++;trusted&&=e.isTrusted};</script>");
    WKWebView *view = web(container);
    ProbeButton *overlay =
        [[ProbeButton alloc] initWithFrame:NSMakeRect(550, 220, 120, 30)];
    overlay.title = @"Host control";
    [window.contentView addSubview:overlay];
    assert(turf_pane_set_visible(pane, 1) == 0);
    [window orderFront:nil];
    pump(.15);
    NSMutableArray *rows = [NSMutableArray array];
    NSUInteger expectedClicks = 0;
    NSRect baselineCaret = NSZeroRect;
    for (NSNumber *factor in @[ @1, @0.5, @0.75, @1.25, @1 ]) {
      CGFloat scale = factor.doubleValue;
      container.frame = NSMakeRect(20.25, 30.5, 300 * scale, 190 * scale);
      container.bounds = NSMakeRect(0, 0, 300, 190);
      pump(.1);
      NSDictionary *before = metrics(pane);
      assert([before[@"width"] intValue] == 300 &&
             [before[@"height"] intValue] == 190);
      NSPoint target = [view convertPoint:NSMakePoint(60, 35) toView:nil];
      clickAt(window, target);
      expectedClicks++;
      expect(pane, @"window.clicks", @(expectedClicks));
      expect(pane, @"window.trusted", @YES);
      // Put a host control over browser content, not merely beside the pane.
      overlay.frame = [container convertRect:NSMakeRect(170, 120, 120, 30)
                                      toView:window.contentView];
      clickAt(window, [overlay convertPoint:NSMakePoint(NSMidX(overlay.bounds),
                                                        NSMidY(overlay.bounds))
                                     toView:nil]);
      expect(pane, @"window.clicks", @(expectedClicks));
      assert(overlay.presses == expectedClicks);
      id<NSTextInputClient> client = focus(window, view, pane, @"input");
      eval(pane, @"document.querySelector('input').value=''; true");
      [client setMarkedText:@"に"
              selectedRange:NSMakeRange(1, 0)
           replacementRange:NSMakeRange(NSNotFound, 0)];
      expect(pane, @"document.querySelector('input').value", @"に");
      assert(marked(client));
      [client insertText:@"日本語" replacementRange:NSMakeRange(NSNotFound, 0)];
      expect(pane, @"document.querySelector('input').value", @"日本語");
      assert(!marked(client));
      NSRect caret = textRect(client);
      NSRect localCaret = [view convertRect:[window convertRectFromScreen:caret]
                                   fromView:nil];
      if (expectedClicks == 1)
        baselineCaret = localCaret;
      BOOL aligned =
          fabs(localCaret.origin.x - baselineCaret.origin.x) <= 2 &&
          fabs(localCaret.origin.y - baselineCaret.origin.y) <= 2 &&
          fabs(localCaret.size.height - baselineCaret.size.height) <= 2;
      fprintf(stdout, "CARET scale=%.2f screen=%s local=%s aligned=%d\n", scale,
              NSStringFromRect(caret).UTF8String,
              NSStringFromRect(localCaret).UTF8String, aligned);
      fflush(stdout);
      assert(aligned);
      NSMutableDictionary *row = [@{
        @"mode" : @"container",
        @"caretScreen" : NSStringFromRect(caret),
        @"caretLocal" : NSStringFromRect(localCaret),
        @"caretAligned" : @(aligned),
        @"scale" : factor,
        @"metrics" : metrics(pane),
        @"hostFootprint" : @(footprint()),
        @"webFootprint" : @(webFootprint(view)),
        @"targetWindowX" : @(target.x),
        @"targetWindowY" : @(target.y)
      } mutableCopy];
      row[@"snapshot"] = snapshot(
          view,
          [folder
              stringByAppendingPathComponent:
                  [NSString stringWithFormat:@"container-%lu.png",
                                             (unsigned long)expectedClicks]]);
      row[@"hostCaptureExit"] = @(captureHost(
          window,
          [folder
              stringByAppendingPathComponent:
                  [NSString stringWithFormat:@"host-%lu.png",
                                             (unsigned long)expectedClicks]]));
      [rows addObject:row];
    }
    // Reattachment followed by magnification is a separate known WebKit defect.
    // Never run that sequence as implicit setup for physical transform testing.
    if (getenv("TURF_PROBE_REATTACH_DIAGNOSTIC")) {
      container.clipsToBounds = NO;
      // Native hit testing must reject the part of a browser outside its host.
      container.frame = NSMakeRect(20.25, 30.5, 200, 150);
      container.bounds = NSMakeRect(0, 0, 200, 150);
      NSPoint clipped = [view convertPoint:NSMakePoint(250, 70)
                                    toView:window.contentView];
      NSView *hit = [window.contentView hitTest:clipped];
      BOOL clipsInput = hit != view && ![hit isDescendantOf:view];
      assert(clipsInput);

      captureHost(window,
                  [folder stringByAppendingPathComponent:@"host-clipped.png"]);
      container.clipsToBounds = YES;
      [container setNeedsDisplay:YES];
      pump(.1);
      captureHost(
          window,
          [folder stringByAppendingPathComponent:@"host-explicit-clip.png"]);
      assert(turf_pane_set_rect(pane, (TurfPaneRect){0, 0, 200, 150}) == 0);
      expect(pane, @"innerWidth", @200);
      expect(pane, @"innerHeight", @150);
      assert(turf_pane_detach(pane) == 0);
      container.frame = NSMakeRect(20.25, 30.5, 225, 142.5);
      container.bounds = NSMakeRect(0, 0, 300, 190);
      assert(turf_pane_attach(pane, (__bridge void *)container,
                              (TurfPaneRect){0, 0, 300, 190}) == 0);
      expect(pane, @"innerWidth", @300);
      expect(pane, @"window.clicks", @(expectedClicks));
      container.frame = NSMakeRect(20.25, 30.5, 300, 190);
      container.bounds = NSMakeRect(0, 0, 300, 190);
    }
    // Compare browser zoom with presentation scaling. Record, do not assume,
    // viewport dimensions and scroll behavior for the two distinct APIs.
    if (getenv("TURF_PROBE_BROWSER_ZOOM"))
      for (NSString *mode in @[ @"pageZoom", @"magnification" ]) {
        for (NSNumber *factor in @[ @1, @0.5, @1.25, @1 ]) {
          eval(pane, @"scrollTo(0,250); true");
          if ([mode isEqual:@"pageZoom"])
            view.pageZoom = factor.doubleValue;
          else
            view.magnification = factor.doubleValue;
          pump(.15);
          captureHost(window,
                      [folder stringByAppendingPathComponent:
                                  [NSString stringWithFormat:@"host-%@-%@.png",
                                                             mode, factor]]);
          [rows addObject:@{
            @"mode" : mode,
            @"scale" : factor,
            @"metrics" : metrics(pane),
            @"hostFootprint" : @(footprint()),
            @"webFootprint" : @(webFootprint(view))
          }];
        }
      }
    // No snapshots in this phase: sample host/WebContent process footprints,
    // which are still not a measurement of GPU-process backing allocations.
    NSMutableArray *stress = [NSMutableArray array];

    for (int round = 0; round < 80; round++) {
      @autoreleasepool {
        double scale = (double[]){1, .5, .75, 1.25}[round % 4];
        container.frame = NSMakeRect(20.25, 30.5, 300 * scale, 190 * scale);
        container.bounds = NSMakeRect(0, 0, 300, 190);
        pump(.03);
        expect(pane, @"innerWidth", @300);
        [stress addObject:@{
          @"round" : @(round),
          @"scale" : @(scale),
          @"hostFootprint" : @(footprint()),
          @"webFootprint" : @(webFootprint(view))
        }];
      }
    }
    container.frame = NSMakeRect(20.25, 30.5, 300, 190);
    container.bounds = NSMakeRect(0, 0, 300, 190);
    eval(pane, @"scrollTo(0,29); true");
    pump(.1);
    int afterZoomCapture = captureHost(
        window, [folder stringByAppendingPathComponent:@"host-after-zoom.png"]);
    NSDictionary *scrollAudit =
        eval(pane,
             @"({devicePixelRatio,visual:{width:visualViewport.width,"
             @"height:visualViewport.height,scale:visualViewport.scale,"
             @"offsetTop:visualViewport.offsetTop},elements:[...document."
             @"querySelectorAll('*')].filter(e=>e.scrollHeight>e.clientHeight||"
             @"e.scrollWidth>e.clientWidth).map(e=>({tag:e.tagName,id:e.id,"
             @"overflow:getComputedStyle(e).overflow,position:getComputedStyle("
             @"e).position,width:e.clientWidth,height:e.clientHeight,"
             @"scrollWidth:e.scrollWidth,scrollHeight:e.scrollHeight}))})");
    NSDictionary *report = @{
      @"os" : NSProcessInfo.processInfo.operatingSystemVersionString,
      @"backingScale" : @(window.backingScaleFactor),
      @"rows" : rows,
      @"scrollAudit" : scrollAudit,
      @"nativeViews" : viewTree(view),
      @"afterZoomCaptureExit" : @(afterZoomCapture),
      @"reattachDiagnostic" :
          @(getenv("TURF_PROBE_REATTACH_DIAGNOSTIC") != NULL),
      @"browserZoomDiagnostic" : @(getenv("TURF_PROBE_BROWSER_ZOOM") != NULL),
      @"stressWithoutSnapshots" : stress,
      @"activated" : @(activated),
      @"becameKey" : @(becameKey)
    };
    NSData *json =
        [NSJSONSerialization dataWithJSONObject:report
                                        options:NSJSONWritingPrettyPrinted
                                          error:nil];
    assert([json
        writeToFile:[folder stringByAppendingPathComponent:@"report.json"]
         atomically:YES]);
    if (getenv("TURF_PROBE_RELOAD_DIAGNOSTIC") && argc == 2) {
      NSString *html = eval(pane, @"document.documentElement.outerHTML");
      load(pane, html.UTF8String);
      pump(.15);
      captureHost(
          window,
          [folder stringByAppendingPathComponent:@"host-after-reload.png"]);
    }
    assert(!activated && !becameKey);
    if (argc == 3)
      interactive(window, container, pane, folder);
    assert(turf_pane_destroy(pane) == 0);
    [window close];
    [NSNotificationCenter.defaultCenter removeObserver:keyObserver];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:activation];
    printf("PASS public container transform/layout/native click/host control "
           "checks; measurements: %s\n",
           folder.UTF8String);
  }
  return 0;
}

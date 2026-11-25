// SPDX-License-Identifier: MPL-2.0
// Standalone WebKit reproduction. No Turf linkage, private APIs, or page
// reload.
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <assert.h>
static void pump(double seconds) {
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
  do {
    NSEvent *e;
    while ((e = [NSApp nextEventMatchingMask:NSEventMaskAny
                                   untilDate:NSDate.distantPast
                                      inMode:NSDefaultRunLoopMode
                                     dequeue:YES]))
      [NSApp sendEvent:e];
    [NSApp updateWindows];
    [NSRunLoop.currentRunLoop
           runMode:NSDefaultRunLoopMode
        beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
  } while (end.timeIntervalSinceNow > 0);
}
static id evaluate(WKWebView *view, NSString *js) {
  __block BOOL done = NO;
  __block id result = nil;
  __block NSError *failure = nil;
  [view evaluateJavaScript:js
         completionHandler:^(id value, NSError *error) {
           result = value;
           failure = error;
           done = YES;
         }];
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!done && end.timeIntervalSinceNow > 0)
    pump(.01);
  assert(done && !failure);
  return result;
}
static void capture(NSWindow *window, NSString *path) {
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
  task.arguments = @[
    @"-x", @"-o",
    [NSString stringWithFormat:@"-l%ld", (long)window.windowNumber], path
  ];
  assert([task launchAndReturnError:nil]);
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:15];
  while (task.running && end.timeIntervalSinceNow > 0)
    pump(.01);
  if (task.running)
    [task terminate];
  [task waitUntilExit];
  assert(task.terminationStatus == 0);
}
int main(int argc, const char **argv) {
  @autoreleasepool {
    assert(argc == 2);
    NSString *folder = @(argv[1]);
    assert([NSFileManager.defaultManager createDirectoryAtPath:folder
                                   withIntermediateDirectories:YES
                                                    attributes:nil
                                                         error:nil]);
    [NSApplication sharedApplication];
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 650, 240)
                                    styleMask:NSWindowStyleMaskTitled
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    window.title = @"Standalone WebKit scrollbar reproduction";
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
    [window
        setFrameOrigin:NSMakePoint(NSMidX(frame) - window.frame.size.width / 2,
                                   NSMinY(frame) + frame.size.height / 6 -
                                       window.frame.size.height / 2)];
    NSView *parent =
        [[NSView alloc] initWithFrame:NSMakeRect(20, 20, 300, 190)];
    [window.contentView addSubview:parent];
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    WKWebView *view = [[WKWebView alloc] initWithFrame:parent.bounds
                                         configuration:config];
    [parent addSubview:view];
    [view loadHTMLString:
              @"<!doctype "
              @"html><style>body{margin:0;height:2000px;background:#def}button{"
              @"position:fixed;top:20px}</style><button>Target</"
              @"button><script>window.ready=true;window.sentinel='preserved';</"
              @"script>"
                 baseURL:nil];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
    while (![evaluate(view, @"window.ready===true") boolValue] &&
           deadline.timeIntervalSinceNow > 0)
      pump(.02);
    assert([evaluate(view, @"window.ready===true") boolValue]);
    [window orderFront:nil];
    pump(.2);
    NSMutableArray *rows = [NSMutableArray array];
    for (int stage = 0; stage < 2; stage++) {
      if (stage) {
        [view removeFromSuperview];
        [parent addSubview:view];
      }
      for (NSNumber *scale in @[ @1, @0.5, @1.25, @1 ]) {
        evaluate(view, @"scrollTo(0,250);true");
        view.magnification = scale.doubleValue;
        pump(.2);
      }
      evaluate(view, @"scrollTo(0,250);true");
      pump(.2);
      NSString *name = stage ? @"reattached.png" : @"baseline.png";
      capture(window, [folder stringByAppendingPathComponent:name]);
      [rows addObject:@{
        @"stage" : name,
        @"state" : evaluate(
            view,
            @"({scrollY,width:innerWidth,height:innerHeight,sentinel})")
      }];
    }
    NSData *json =
        [NSJSONSerialization dataWithJSONObject:@{
          @"os" : NSProcessInfo.processInfo.operatingSystemVersionString,
          @"webkit" : [NSBundle bundleForClass:WKWebView.class]
                  .infoDictionary[@"CFBundleVersion"]
              ?: @"unknown",
          @"scale" : @(window.backingScaleFactor),
          @"rows" : rows
        }
                                        options:NSJSONWritingPrettyPrinted
                                          error:nil];
    assert([json
        writeToFile:[folder stringByAppendingPathComponent:@"report.json"]
         atomically:YES]);
    [view removeFromSuperview];
    [window close];
    puts("RECORDED: compare baseline.png and reattached.png; visual defect is "
         "not an automatic pass");
  }
  return 0;
}

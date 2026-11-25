// SPDX-License-Identifier: MPL-2.0
#define main paneVerificationMain
#include "pane_verification_macos.m"
#undef main
static const char *scene =
    "<!doctype "
    "html><style>body{margin:0;background:rgb(20,40,60)}#red{position:absolute;"
    "left:20px;top:30px;width:80px;height:50px;background:rgb(255,0,0)}</"
    "style><div id=red></div>";
static TurfPaneImage capture(TurfPane *pane, const char *options) {
  uint64_t id = ++ident;
  assert(turf_pane_capture(pane, id, options, 5000) == 0);
  NSDictionary *e = nextEvent(pane, TURF_PANE_CAPTURED, id, 10);
  if ([e[@"status"] intValue]) {
    NSLog(@"capture failed: %@", e);
    abort();
  }
  TurfPaneImage image = {0};
  assert(turf_pane_take_capture(pane, id, &image) == 0);
  TurfPaneImage duplicate = {0};
  assert(turf_pane_take_capture(pane, id, &duplicate) == TURF_PANE_INVALID);
  assert(image.data && image.byte_count > 8 &&
         !memcmp(image.data, "\x89PNG\r\n\x1a\n", 8));
  assert(image.width == image.region.width * image.scale_x);
  assert(image.height == image.region.height * image.scale_y);
  return image;
}
static void failure(TurfPane *pane, const char *options, uint32_t status) {
  uint64_t id = ++ident;
  assert(turf_pane_capture(pane, id, options, 5000) == 0);
  NSDictionary *e = nextEvent(pane, TURF_PANE_CAPTURED, id, 10);
  if ([e[@"status"] unsignedIntValue] != status) {
    NSLog(@"wrong error %@ for %s", e, options);
    abort();
  }
  TurfPaneImage image = {0};
  assert(turf_pane_take_capture(pane, id, &image) == TURF_PANE_INVALID);
}
int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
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
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 240)
                                    styleMask:NSWindowStyleMaskTitled
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    NSView *parent = window.contentView;
    TurfPane *p = create(parent);
    assert(turf_pane_set_visible(p, 1) == 0);
    load(p, scene);
    assert(turf_pane_capture(p, ++ident, "[]", 5000) == TURF_PANE_INVALID);
    assert(turf_pane_capture(p, ++ident, "{", 5000) == TURF_PANE_INVALID);
    TurfPaneImage rect =
        capture(p, "{\"rect\":{\"x\":20,\"y\":30,\"width\":80,\"height\":50}}");
    NSData *rectBytes = [NSData dataWithBytes:rect.data length:rect.byte_count];
    NSBitmapImageRep *pixels = [NSBitmapImageRep imageRepWithData:rectBytes];
    NSColor *red = [[pixels colorAtX:pixels.pixelsWide / 2
                                   y:pixels.pixelsHigh / 2]
        colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    assert(red.redComponent > .9 && red.greenComponent < .25 &&
           red.blueComponent < .15);
    assert(rect.region.x == 20 && rect.region.y == 30 &&
           rect.region.width == 80 && rect.region.height == 50);
    turf_pane_image_release(&rect);
    assert(!rect.owner && !rect.data);
    TurfPaneImage selector = capture(p, "{\"selector\":\"#red\"}");
    assert(
        [rectBytes isEqualToData:[NSData dataWithBytes:selector.data
                                                length:selector.byte_count]]);
    turf_pane_image_release(&selector);
    TurfPaneImage padding = capture(p, "{\"selector\":\"#red\",\"padding\":4}");
    assert(padding.region.x == 16 && padding.region.y == 26 &&
           padding.region.width == 88 && padding.region.height == 58);
    turf_pane_image_release(&padding);
    const char *edges[] = {
        "{\"rect\":{\"x\":-10,\"y\":-10,\"width\":20,\"height\":20}}",
        "{\"rect\":{\"x\":290,\"y\":180,\"width\":20,\"height\":20}}"};
    for (int i = 0; i < 2; i++) {
      TurfPaneImage image = capture(p, edges[i]);
      assert(image.region.width == 10 && image.region.height == 10);
      turf_pane_image_release(&image);
    }
    TurfPaneImage fractional = capture(
        p, "{\"rect\":{\"x\":10.4,\"y\":48.6,\"width\":99.3,\"height\":50.2}}");
    assert(fractional.region.x == 10 && fractional.region.y == 48 &&
           fractional.region.width == 100 && fractional.region.height == 51);
    turf_pane_image_release(&fractional);
    failure(p, "{\"selector\":\"#missing\"}", TURF_PANE_CAPTURE_NOT_FOUND);
    failure(p, "{\"selector\":\"##bad\"}", TURF_PANE_CAPTURE_INVALID);
    failure(p, "{\"padding\":0}", TURF_PANE_CAPTURE_INVALID);
    failure(p, "{\"selector\":\"#red\",\"padding\":-1}",
            TURF_PANE_CAPTURE_INVALID);
    failure(p, "{\"selector\":\"#red\",\"rect\":{}}",
            TURF_PANE_CAPTURE_INVALID);
    failure(p, "{\"rect\":{\"x\":0,\"y\":0,\"width\":0,\"height\":1}}",
            TURF_PANE_CAPTURE_INVALID);
    failure(p, "{\"rect\":{\"x\":900,\"y\":0,\"width\":10,\"height\":10}}",
            TURF_PANE_CAPTURE_INVALID);
    // A host overlay must not appear in browser-only capture.
    NSBox *overlay = [[NSBox alloc] initWithFrame:parent.bounds];
    overlay.boxType = NSBoxCustom;
    overlay.fillColor = NSColor.greenColor;
    [parent addSubview:overlay positioned:NSWindowAbove relativeTo:nil];
    TurfPaneImage browserOnly = capture(p, "{\"selector\":\"#red\"}");
    assert([rectBytes
        isEqualToData:[NSData dataWithBytes:browserOnly.data
                                     length:browserOnly.byte_count]]);
    turf_pane_image_release(&browserOnly);
    [overlay removeFromSuperview];
    NSTimeInterval started = NSProcessInfo.processInfo.systemUptime;
    double nativeScale = 0;
    size_t largest = 0;
    for (int i = 0; i < 20; i++) {
      TurfPaneImage sample = capture(
          p, "{\"rect\":{\"x\":20,\"y\":30,\"width\":80,\"height\":50}}");
      nativeScale = sample.scale_x;
      largest = MAX(largest, sample.byte_count);
      turf_pane_image_release(&sample);
    }
    printf("CAPTURE: 20 sequential 80x50-point crops, scale %.1f, mean %.2f ms "
           "including polling, largest PNG %zu bytes\n",
           nativeScale,
           (NSProcessInfo.processInfo.systemUptime - started) * 1000 / 20,
           largest);
    uint64_t id = ++ident;
    assert(turf_pane_capture(p, id, "{}", 5000) == 0);
    assert(turf_pane_capture(p, ++ident, "{}", 5000) == TURF_PANE_BUSY);
    assert(turf_pane_cancel(p, id) == 0);
    assert([nextEvent(p, TURF_PANE_CAPTURED, id, 5)[@"status"] intValue] ==
           TURF_PANE_CANCELLED);
    assert(turf_pane_capture(p, ++ident, "{}", 5000) == TURF_PANE_BUSY);
    pump(.25);
    id = ++ident;
    assert(turf_pane_capture(p, id, "{}", 5000) == 0);
    assert(turf_pane_set_rect(p, (TurfPaneRect){0, 0, 301, 190}) == 0);
    assert([nextEvent(p, TURF_PANE_CAPTURED, id, 5)[@"status"] intValue] ==
           TURF_PANE_STALE);
    assert(turf_pane_set_rect(p, (TurfPaneRect){0, 0, 300, 190}) == 0);
    id = ++ident;
    assert(turf_pane_capture(p, id, "{}", 5000) == 0);
    assert(turf_pane_load_html(p, scene) == 0);
    assert([nextEvent(p, TURF_PANE_CAPTURED, id, 5)[@"status"] intValue] ==
           TURF_PANE_STALE);
    pump(.3);
    // An owned result survives later polls and destruction of its originating
    // pane.
    TurfPaneImage owned = capture(p, "{}");
    assert(owned.region.width == 300 && owned.region.height == 190);
    id = ++ident;
    assert(turf_pane_capture(p, id, "{}", 5000) == 0);
    assert(turf_pane_close(p) == 0);
    assert([nextEvent(p, TURF_PANE_CAPTURED, id, 5)[@"status"] intValue] ==
           TURF_PANE_CANCELLED);
    assert(turf_pane_destroy(p) == 0);
    assert([NSBitmapImageRep
        imageRepWithData:[NSData dataWithBytes:owned.data
                                        length:owned.byte_count]]);
    turf_pane_image_release(&owned);
    pump(.2);
    NSHashTable *retained = NSHashTable.weakObjectsHashTable;
    for (int i = 0; i < 12; i++) {
      @autoreleasepool {
        p = create(parent);
        [retained addObject:(__bridge NSObject *)p];
        [retained addObject:web(parent)];
        load(p, scene);
        uint64_t request = ++ident;
        assert(turf_pane_capture(p, request, "{\"selector\":\"#red\"}", 5000) ==
               0);
        if (i % 2) {
          assert([nextEvent(p, TURF_PANE_CAPTURED, request, 10)[@"status"]
                     intValue] == 0);
          NSDictionary *last = [(__bridge NSObject *)p valueForKey:@"last"];
          [retained addObject:last[@"capture"][@"data"]];
          // Deliberately leave the polled image untaken.
        }
        assert(turf_pane_destroy(p) == 0);
      }
      NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
      do {
        @autoreleasepool {
          pump(.02);
        }
      } while (retained.allObjects.count && deadline.timeIntervalSinceNow > 0);
      assert(retained.allObjects.count == 0);
    }
    assert(parent.subviews.count == 0 && !window.visible && !window.keyWindow &&
           !activated);
    [window close];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:observer];
    puts("PASS pane capture: pixels, selector/rect parity, padding/clipping, "
         "validation, native capacity, cancellation, stale navigation/resize, "
         "owned lifetime, pending teardown, no activation");
  }
  return 0;
}

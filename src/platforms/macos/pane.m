// SPDX-License-Identifier: MPL-2.0
#import "../../../include/turf_pane.h"
#import "screenshot.h"
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <math.h>
#include <string.h>

static const size_t limit = 1024 * 1024;
@interface TurfNativePaneRequest : NSObject
@property uint64_t ident, document;
@property uint32_t kind;
@property NSDictionary *capture;
@property BOOL finished;
@property dispatch_source_t timer;
@end
@implementation TurfNativePaneRequest
@end

@interface TurfNativePaneOwner : NSObject <WKNavigationDelegate, WKUIDelegate>
@property WKWebView *view;
@property WKNavigation *navigation;
@property(weak) NSView *parent;
@property NSMutableDictionary<NSNumber *, TurfNativePaneRequest *> *requests;
@property NSMutableArray<NSDictionary *> *results, *notices;
@property NSDictionary *last;
@property uint64_t generation, lost, geometry;
@property BOOL capturePending, captureTaken;
@property NSUInteger nativePending;
@property BOOL closed, destroyed, wakeQueued;
@property TurfPaneWake wake;
@property void *context;
- (void)notify;
- (void)finish:(TurfNativePaneRequest *)request
        status:(uint32_t)status
          text:(NSString *)text;
- (void)invalidateRequests;
@end

@implementation TurfNativePaneOwner
- (void)notify {
  if (!self.wake || self.wakeQueued || self.destroyed)
    return;
  self.wakeQueued = YES;
  __weak TurfNativePaneOwner *weak = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    TurfNativePaneOwner *p = weak;
    if (!p || p.destroyed)
      return;
    p.wakeQueued = NO;
    if ((p.results.count || p.notices.count) && p.wake)
      p.wake(p.context);
  });
}
- (void)notice:(uint32_t)kind text:(NSString *)text {
  if (self.closed)
    return;
  if (self.notices.count == 64) {
    [self.notices removeObjectAtIndex:0];
    self.lost++;
  }
  if ([text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > limit)
    text = @"Native event text exceeded limit";
  [self.notices addObject:@{
    @"kind" : @(kind),
    @"status" : @0,
    @"id" : @0,
    @"document" : @(self.generation),
    @"text" : text ?: @""
  }];
  [self notify];
}
- (void)finish:(TurfNativePaneRequest *)r
        status:(uint32_t)status
          text:(NSString *)text {
  if (!r || self.destroyed || r.finished || self.requests[@(r.ident)] != r)
    return;
  r.finished = YES;
  if (r.timer) {
    dispatch_source_cancel(r.timer);
    r.timer = nil;
  }
  [self.results addObject:@{
    @"kind" : @(r.kind),
    @"capture" : r.capture ?: NSNull.null,
    @"status" : @(status),
    @"id" : @(r.ident),
    @"document" : @(r.document),
    @"text" : text ?: @""
  }];
  [self notify];
}
- (void)invalidateRequests {
  self.generation++;
  for (TurfNativePaneRequest *r in self.requests.allValues)
    [self finish:r status:TURF_PANE_STALE text:@"Document changed"];
}
- (void)webView:(WKWebView *)view
    didStartProvisionalNavigation:(WKNavigation *)navigation {
  (void)view;
  self.navigation = navigation;
  [self invalidateRequests];
}
- (void)webView:(WKWebView *)view
    didFinishNavigation:(WKNavigation *)navigation {
  if (navigation == self.navigation)
    [self notice:TURF_PANE_LOADED text:view.URL.absoluteString];
}
- (void)webView:(WKWebView *)view
    didFailNavigation:(WKNavigation *)navigation
            withError:(NSError *)error {
  (void)view;
  if (navigation == self.navigation)
    [self notice:TURF_PANE_NAVIGATION_FAILED text:error.localizedDescription];
}
- (void)webView:(WKWebView *)view
    didFailProvisionalNavigation:(WKNavigation *)navigation
                       withError:(NSError *)error {
  [self webView:view didFailNavigation:navigation withError:error];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)view {
  (void)view;
  self.generation++;
  for (TurfNativePaneRequest *r in self.requests.allValues)
    [self finish:r
          status:TURF_PANE_PROCESS_ERROR
            text:@"WebContent process terminated"];
  [self notice:TURF_PANE_PROCESS_TERMINATED
          text:@"WebContent process terminated; host must choose recovery"];
}
// An embedded pane must never open a nested modal loop inside its host.
- (void)webView:(WKWebView *)v
    runJavaScriptAlertPanelWithMessage:(NSString *)m
                      initiatedByFrame:(WKFrameInfo *)f
                     completionHandler:(void (^)(void))done {
  (void)v;
  (void)m;
  (void)f;
  done();
}
- (void)webView:(WKWebView *)v
    runJavaScriptConfirmPanelWithMessage:(NSString *)m
                        initiatedByFrame:(WKFrameInfo *)f
                       completionHandler:(void (^)(BOOL))done {
  (void)v;
  (void)m;
  (void)f;
  done(NO);
}
- (void)webView:(WKWebView *)v
    runJavaScriptTextInputPanelWithPrompt:(NSString *)m
                              defaultText:(NSString *)t
                         initiatedByFrame:(WKFrameInfo *)f
                        completionHandler:(void (^)(NSString *))done {
  (void)v;
  (void)m;
  (void)t;
  (void)f;
  done(nil);
}
@end

static int check(TurfPane *handle, BOOL allowClosed) {
  if (!NSThread.isMainThread)
    return TURF_PANE_WRONG_THREAD;
  if (!handle)
    return TURF_PANE_INVALID;
  TurfNativePaneOwner *p = (__bridge TurfNativePaneOwner *)handle;
  return !allowClosed && p.closed ? TURF_PANE_CLOSED : TURF_PANE_OK;
}
#define PANE(allowClosed)                                                      \
  int err = check(handle, allowClosed);                                        \
  if (err)                                                                     \
    return err;                                                                \
  TurfNativePaneOwner *p = (__bridge TurfNativePaneOwner *)handle
static BOOL validRect(TurfPaneRect r) {
  return isfinite(r.x) && isfinite(r.y) && isfinite(r.width) &&
         isfinite(r.height) && fabs(r.x) <= 1e7 && fabs(r.y) <= 1e7 &&
         r.width >= 1 && r.height >= 1 && r.width <= 8192 && r.height <= 8192;
}
static NSString *string(const char *text) {
  if (!text || strnlen(text, limit + 1) > limit)
    return nil;
  return [NSString stringWithUTF8String:text];
}
static void relinquish(TurfNativePaneOwner *p) {
  NSResponder *r = p.view.window.firstResponder;
  if ([r isKindOfClass:NSView.class] &&
      (r == p.view || [(NSView *)r isDescendantOf:p.view]))
    [p.view.window makeFirstResponder:nil];
}
static void setRect(TurfNativePaneOwner *p, TurfPaneRect r) {
  p.geometry++;
  NSRect b = p.parent.bounds;
  p.view.frame = NSMakeRect(
      b.origin.x + r.x,
      b.origin.y + (p.parent.isFlipped ? r.y : b.size.height - r.y - r.height),
      r.width, r.height);
}
uint32_t turf_pane_abi_version(void) { return 1; }
int turf_pane_create(void *parent, TurfPaneRect r, TurfPaneWake wake,
                     void *context, TurfPane **out) {
  if (!NSThread.isMainThread)
    return TURF_PANE_WRONG_THREAD;
  if (!out)
    return TURF_PANE_INVALID;
  *out = NULL;
  if (!NSApp || !parent || ![(__bridge id)parent isKindOfClass:NSView.class] ||
      !validRect(r))
    return TURF_PANE_INVALID;
  TurfNativePaneOwner *p = [TurfNativePaneOwner new];
  p.parent = (__bridge NSView *)parent;
  p.wake = wake;
  p.context = context;
  p.generation = 1;
  p.requests = [NSMutableDictionary new];
  p.results = [NSMutableArray new];
  p.notices = [NSMutableArray new];
  WKWebViewConfiguration *config = [WKWebViewConfiguration new];
  config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
  p.view = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
  p.view.navigationDelegate = p;
  p.view.UIDelegate = p;
  p.view.hidden = YES;
  [p.parent addSubview:p.view];
  setRect(p, r);
  *out = (TurfPane *)CFBridgingRetain(p);
  return TURF_PANE_OK;
}
int turf_pane_attach(TurfPane *handle, void *parent, TurfPaneRect r) {
  PANE(NO);
  if (!parent || ![(__bridge id)parent isKindOfClass:NSView.class] ||
      !validRect(r))
    return TURF_PANE_INVALID;
  relinquish(p);
  [p.view removeFromSuperview];
  p.parent = (__bridge NSView *)parent;
  [p.parent addSubview:p.view];
  setRect(p, r);
  return 0;
}
int turf_pane_detach(TurfPane *handle) {
  PANE(NO);
  p.geometry++;
  relinquish(p);
  [p.view removeFromSuperview];
  p.parent = nil;
  return 0;
}
int turf_pane_set_rect(TurfPane *handle, TurfPaneRect r) {
  PANE(NO);
  if (!validRect(r) || !p.parent)
    return TURF_PANE_INVALID;
  setRect(p, r);
  return 0;
}
int turf_pane_set_visible(TurfPane *handle, int visible) {
  PANE(NO);
  if (!visible)
    relinquish(p);
  p.view.hidden = !visible;
  return 0;
}
int turf_pane_load_html(TurfPane *handle, const char *html) {
  PANE(NO);
  NSString *s = string(html);
  if (!s)
    return TURF_PANE_INVALID;
  [p invalidateRequests];
  p.navigation = [p.view loadHTMLString:s baseURL:nil];
  return 0;
}
int turf_pane_load_url(TurfPane *handle, const char *url) {
  PANE(NO);
  NSString *s = string(url);
  NSURL *u = s ? [NSURL URLWithString:s] : nil;
  if (!u || ![@[ @"http", @"https", @"about" ]
                containsObject:u.scheme.lowercaseString])
    return TURF_PANE_INVALID;
  [p invalidateRequests];
  p.navigation = [p.view loadRequest:[NSURLRequest requestWithURL:u]];
  return 0;
}
int turf_pane_evaluate(TurfPane *handle, uint64_t ident, const char *js,
                       uint32_t timeout) {
  PANE(NO);
  NSString *s = string(js);
  if (!ident || !s || timeout < 1 || timeout > 30000)
    return TURF_PANE_INVALID;
  if (p.requests.count >= 32 || p.nativePending >= 32 || p.requests[@(ident)])
    return TURF_PANE_BUSY;
  TurfNativePaneRequest *r = [TurfNativePaneRequest new];
  r.ident = ident;
  r.kind = TURF_PANE_EVALUATED;
  r.document = p.generation;
  p.requests[@(ident)] = r;
  __weak TurfNativePaneOwner *weak = p;
  r.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                   dispatch_get_main_queue());
  dispatch_source_set_timer(
      r.timer,
      dispatch_time(DISPATCH_TIME_NOW, (int64_t)timeout * NSEC_PER_MSEC),
      DISPATCH_TIME_FOREVER, NSEC_PER_MSEC);
  __weak TurfNativePaneRequest *weakRequest = r;
  dispatch_source_set_event_handler(r.timer, ^{
    [weak finish:weakRequest
          status:TURF_PANE_TIMEOUT
            text:@"Evaluation deadline expired; JavaScript may still run"];
  });
  dispatch_resume(r.timer);
  p.nativePending++;
  [p.view
      evaluateJavaScript:s
       completionHandler:^(id value, NSError *error) {
         TurfNativePaneOwner *owner = weak;
         if (owner && owner.nativePending)
           owner.nativePending--;
         if (!owner || owner.destroyed || r.finished)
           return;
         if (owner.generation != r.document) {
           [owner finish:r status:TURF_PANE_STALE text:@"Document changed"];
           return;
         }
         if (error) {
           NSString *message = error.userInfo[@"WKJavaScriptExceptionMessage"]
                                   ?: error.localizedDescription;
           if ([message lengthOfBytesUsingEncoding:NSUTF8StringEncoding] >
               limit)
             message = @"JavaScript error exceeds limit";
           uint32_t status = TURF_PANE_NATIVE_ERROR;
           if ([error.domain isEqual:WKErrorDomain]) {
             if (error.code == WKErrorWebContentProcessTerminated)
               status = TURF_PANE_PROCESS_ERROR;
             else if (error.code == WKErrorJavaScriptExceptionOccurred)
               status = TURF_PANE_SCRIPT_ERROR;
             else if (error.code == WKErrorJavaScriptResultTypeIsUnsupported)
               status = TURF_PANE_RESULT_ERROR;
           }
           [owner finish:r status:status text:message];
           return;
         }
         NSError *encoding = nil;
         NSData *data = [NSJSONSerialization
             dataWithJSONObject:value ?: NSNull.null
                        options:NSJSONWritingFragmentsAllowed
                          error:&encoding];
         if (!data || encoding || data.length > limit) {
           [owner finish:r
                  status:TURF_PANE_RESULT_ERROR
                    text:@"Result is not serializable JSON or exceeds 1 MiB"];
           return;
         }
         [owner finish:r
                status:0
                  text:[[NSString alloc] initWithData:data
                                             encoding:NSUTF8StringEncoding]];
       }];
  return 0;
}
int turf_pane_capture(TurfPane *handle, uint64_t ident, const char *options,
                      uint32_t timeout) {
  PANE(NO);
  NSString *source = string(options);
  if (!ident || !source || timeout < 1 || timeout > 30000)
    return TURF_PANE_INVALID;
  id params = [NSJSONSerialization
      JSONObjectWithData:[source dataUsingEncoding:NSUTF8StringEncoding]
                 options:0
                   error:nil];
  if (![params isKindOfClass:NSDictionary.class])
    return TURF_PANE_INVALID;
  if (p.capturePending || p.requests.count >= 32 || p.requests[@(ident)])
    return TURF_PANE_BUSY;
  for (TurfNativePaneRequest *r in p.requests.allValues)
    if (r.kind == TURF_PANE_CAPTURED)
      return TURF_PANE_BUSY;
  TurfNativePaneRequest *r = [TurfNativePaneRequest new];
  r.ident = ident;
  r.document = p.generation;
  r.kind = TURF_PANE_CAPTURED;
  p.requests[@(ident)] = r;
  uint64_t geometry = p.geometry;
  __weak TurfNativePaneOwner *weak = p;
  __weak TurfNativePaneRequest *weakRequest = r;
  r.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                   dispatch_get_main_queue());
  dispatch_source_set_timer(
      r.timer,
      dispatch_time(DISPATCH_TIME_NOW, (int64_t)timeout * NSEC_PER_MSEC),
      DISPATCH_TIME_FOREVER, NSEC_PER_MSEC);
  dispatch_source_set_event_handler(r.timer, ^{
    [weak finish:weakRequest
          status:TURF_PANE_TIMEOUT
            text:@"Capture deadline expired"];
  });
  dispatch_resume(r.timer);
  p.capturePending = YES;
  WKWebView *view = p.view;
  turfScreenshot(
      view, params, 16 * 1024 * 1024, 16 * 1024 * 1024,
      ^BOOL {
        TurfNativePaneOwner *owner = weak;
        return owner && !owner.closed && !owner.destroyed && !r.finished &&
               owner.view == view && owner.generation == r.document &&
               owner.geometry == geometry;
      },
      ^(id result, NSInteger code, NSString *message) {
        TurfNativePaneOwner *owner = weak;
        if (!owner)
          return;
        owner.capturePending = NO;
        if (owner.destroyed || r.finished)
          return;
        if (owner.generation != r.document || owner.geometry != geometry) {
          [owner finish:r
                 status:TURF_PANE_STALE
                   text:@"Page or pane geometry changed during capture; retry"];
          return;
        }
        uint32_t status = TURF_PANE_SUCCESS;
        if (code == -32602)
          status = TURF_PANE_CAPTURE_INVALID;
        else if (code == -32004)
          status = result[@"selector"] && [message hasPrefix:@"No element"]
                       ? TURF_PANE_CAPTURE_NOT_FOUND
                       : TURF_PANE_STALE;
        else if (code == -32003)
          status = TURF_PANE_RESULT_ERROR;
        else if (code)
          status = TURF_PANE_NATIVE_ERROR;
        if (!status)
          r.capture = result;
        if ([message lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > limit)
          message = @"Capture error text exceeds 1 MiB";
        [owner finish:r status:status text:message ?: @"png"];
      });
  return 0;
}
int turf_pane_take_capture(TurfPane *handle, uint64_t ident,
                           TurfPaneImage *out) {
  PANE(YES);
  if (!out || p.captureTaken ||
      [p.last[@"kind"] unsignedIntValue] != TURF_PANE_CAPTURED ||
      [p.last[@"status"] unsignedIntValue] != 0 ||
      [p.last[@"id"] unsignedLongLongValue] != ident)
    return TURF_PANE_INVALID;
  NSDictionary *image = p.last[@"capture"], *region = image[@"region"];
  NSData *bytes = image[@"data"];
  TurfPaneRect rect = {[region[@"x"] doubleValue],
                       [region[@"y"] doubleValue],
                       [region[@"width"] doubleValue],
                       [region[@"height"] doubleValue]};
  uint32_t width = [image[@"width"] unsignedIntValue],
           height = [image[@"height"] unsignedIntValue];
  *out = (TurfPaneImage){bytes.bytes,
                         bytes.length,
                         ident,
                         [p.last[@"document"] unsignedLongLongValue],
                         width,
                         height,
                         rect,
                         width / rect.width,
                         height / rect.height,
                         (void *)CFBridgingRetain(bytes)};
  p.captureTaken = YES;
  return 0;
}
void turf_pane_image_release(TurfPaneImage *image) {
  if (!image || !image->owner)
    return;
  (void)CFBridgingRelease(image->owner);
  memset(image, 0, sizeof(*image));
}
int turf_pane_cancel(TurfPane *handle, uint64_t ident) {
  PANE(YES);
  TurfNativePaneRequest *r = p.requests[@(ident)];
  if (!r)
    return TURF_PANE_INVALID;
  [p finish:r
      status:TURF_PANE_CANCELLED
        text:r.kind == TURF_PANE_CAPTURED
                 ? @"Capture cancelled; native snapshot may still complete"
                 : @"Result cancelled; JavaScript may still run"];
  return 0;
}
int turf_pane_poll(TurfPane *handle, TurfPaneEvent *out, int *has) {
  PANE(YES);
  if (!out || !has)
    return TURF_PANE_INVALID;
  *has = 0;
  NSMutableArray *queue = p.results.count ? p.results : p.notices;
  if (!queue.count)
    return 0;
  p.last = queue.firstObject;
  p.captureTaken = NO;
  [queue removeObjectAtIndex:0];
  NSDictionary *e = p.last;
  *out = (TurfPaneEvent){[e[@"kind"] unsignedIntValue],
                         [e[@"status"] unsignedIntValue],
                         [e[@"id"] unsignedLongLongValue],
                         [e[@"document"] unsignedLongLongValue],
                         [e[@"text"] UTF8String]};
  if (out->request_id)
    [p.requests removeObjectForKey:@(out->request_id)];
  *has = 1;
  return 0;
}
int turf_pane_lost_events(TurfPane *handle, uint64_t *out) {
  PANE(YES);
  if (!out)
    return TURF_PANE_INVALID;
  *out = p.lost;
  return 0;
}
int turf_pane_close(TurfPane *handle) {
  PANE(YES);
  if (p.closed)
    return 0;
  p.closed = YES;
  for (TurfNativePaneRequest *r in p.requests.allValues)
    [p finish:r status:TURF_PANE_CANCELLED text:@"Pane closed"];
  relinquish(p);
  p.view.navigationDelegate = nil;
  p.view.UIDelegate = nil;
  [p.view stopLoading];
  [p.view removeFromSuperview];
  p.view = nil;
  p.parent = nil;
  p.navigation = nil;
  return 0;
}
int turf_pane_destroy(TurfPane *handle) {
  PANE(YES);
  turf_pane_close(handle);
  p.destroyed = YES;
  p.wake = NULL;
  p.context = NULL;
  [p.results removeAllObjects];
  [p.notices removeAllObjects];
  [p.requests removeAllObjects];
  p.last = nil;
  (void)CFBridgingRelease(handle);
  return 0;
}

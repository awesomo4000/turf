// SPDX-License-Identifier: MPL-2.0
// Shared native capture engine for automation and host-owned panes.
#pragma once
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <math.h>
typedef void (^TurfScreenshotReply)(id result, NSInteger code,
                                    NSString *message);
static NSDictionary *snapshotRegion(NSRect rect) {
  return @{
    @"x" : @(rect.origin.x),
    @"y" : @(rect.origin.y),
    @"width" : @(rect.size.width),
    @"height" : @(rect.size.height)
  };
}

// Coordinates are webview points from the top-left, independent of screen
// scale.
static BOOL automationNumber(id value) {
  return [value isKindOfClass:NSNumber.class] &&
         CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
         isfinite([value doubleValue]);
}

static BOOL snapshotRect(id value, NSRect *rect) {
  if (![value isKindOfClass:NSDictionary.class])
    return NO;
  for (NSString *key in @[ @"x", @"y", @"width", @"height" ]) {
    if (!automationNumber(value[key]))
      return NO;
  }
  *rect =
      NSMakeRect([value[@"x"] doubleValue], [value[@"y"] doubleValue],
                 [value[@"width"] doubleValue], [value[@"height"] doubleValue]);
  return rect->size.width > 0 && rect->size.height > 0;
}

static BOOL clipSnapshotRect(NSRect requested, double padding, NSSize viewport,
                             NSRect *result) {
  double left = requested.origin.x - padding,
         top = requested.origin.y - padding;
  double right = requested.origin.x + requested.size.width + padding;
  double bottom = requested.origin.y + requested.size.height + padding;
  if (!isfinite(left) || !isfinite(top) || !isfinite(right) ||
      !isfinite(bottom))
    return NO;
  left = MAX(0, left);
  top = MAX(0, top);
  right = MIN(viewport.width, right);
  bottom = MIN(viewport.height, bottom);
  if (right <= left || bottom <= top)
    return NO;
  // WebKit snapshots enclose the source rect in whole view coordinates. Report
  // that same outward-rounded region so annotation offsets remain meaningful.
  left = floor(left);
  top = floor(top);
  right = MIN(viewport.width, ceil(right));
  bottom = MIN(viewport.height, ceil(bottom));
  *result = NSMakeRect(left, top, right - left, bottom - top);
  return YES;
}

static void turfCaptureRegion(WKWebView *view, NSRect region, BOOL full,
                              NSRect bounds, NSUInteger maxPNG,
                              NSUInteger maxPixels, BOOL (^valid)(void),
                              TurfScreenshotReply reply) {
  if (!valid() || !NSEqualRects(view.bounds, bounds)) {
    reply(nil, -32004, @"Page or viewport changed during screenshot; retry");
    return;
  }
  double scale = view.window.backingScaleFactor ?: 1;
  if (maxPixels &&
      region.size.width * region.size.height * scale * scale > maxPixels) {
    reply(nil, -32003, @"Capture exceeds the native pixel limit");
    return;
  }
  WKSnapshotConfiguration *configuration = nil;
  if (!full) {
    configuration = [WKSnapshotConfiguration new];
    NSRect native = region;
    if (!view.isFlipped)
      native.origin.y = bounds.size.height - NSMaxY(region);
    native.origin.x += bounds.origin.x;
    native.origin.y += bounds.origin.y;
    configuration.rect = NSRectToCGRect(native);
  }
  // Keep the original nil configuration and PNG encoder for a full capture.
  [view
      takeSnapshotWithConfiguration:configuration
                  completionHandler:^(NSImage *image, NSError *error) {
                    if (!valid() || !NSEqualRects(view.bounds, bounds)) {
                      reply(
                          nil, -32004,
                          @"Page or viewport changed during screenshot; retry");
                      return;
                    }
                    if (error || !image) {
                      reply(nil, -32002,
                            error.localizedDescription ?: @"Snapshot failed");
                      return;
                    }
                    NSBitmapImageRep *bitmap = [NSBitmapImageRep
                        imageRepWithData:image.TIFFRepresentation];
                    if (maxPixels &&
                        (double)bitmap.pixelsWide * bitmap.pixelsHigh >
                            maxPixels) {
                      reply(nil, -32003,
                            @"Capture exceeds the native pixel limit");
                      return;
                    }
                    NSData *png =
                        [bitmap representationUsingType:NSBitmapImageFileTypePNG
                                             properties:@{}];
                    if (!png)
                      reply(nil, -32002, @"PNG encoding failed");
                    else if (png.length > maxPNG)
                      reply(nil, -32003, @"PNG exceeds capture byte limit");
                    else
                      reply(
                          @{
                            @"format" : @"png",
                            @"data" : png,
                            @"width" : @(bitmap.pixelsWide),
                            @"height" : @(bitmap.pixelsHigh),
                            @"region" : snapshotRegion(region)
                          },
                          0, nil);
                  }];
}

static void turfScreenshot(WKWebView *view, NSDictionary *params,
                           NSUInteger maxPNG, NSUInteger maxPixels,
                           BOOL (^valid)(void), TurfScreenshotReply reply) {
  BOOL hasRect = params[@"rect"] != nil,
       hasSelector = params[@"selector"] != nil;
  id paddingValue = params[@"padding"];
  if (hasRect && hasSelector) {
    reply(nil, -32602,
          @"rect and selector are mutually exclusive; provide only one");
    return;
  }
  if (paddingValue && !hasRect && !hasSelector) {
    reply(nil, -32602, @"padding requires rect or selector");
    return;
  }
  if (paddingValue &&
      (!automationNumber(paddingValue) || [paddingValue doubleValue] < 0)) {
    reply(nil, -32602, @"padding must be a finite nonnegative number");
    return;
  }
  double padding = paddingValue ? [paddingValue doubleValue] : 0;
  NSRect bounds = view.bounds;
  if (bounds.size.width <= 0 || bounds.size.height <= 0) {
    reply(nil, -32004, @"Viewport has no visible area");
    return;
  }
  if (!hasRect && !hasSelector) {
    turfCaptureRegion(view,
                      NSMakeRect(0, 0, bounds.size.width, bounds.size.height),
                      YES, bounds, maxPNG, maxPixels, valid, reply);
    return;
  }
  if (hasRect) {
    NSRect requested, region;
    if (!snapshotRect(params[@"rect"], &requested) ||
        !clipSnapshotRect(requested, padding, bounds.size, &region)) {
      reply(nil, -32602,
            @"rect requires finite x/y and positive width/height, with a "
            @"nonempty viewport intersection after padding");
      return;
    }
    turfCaptureRegion(view, region, NO, bounds, maxPNG, maxPixels, valid,
                      reply);
    return;
  }
  NSString *selector = params[@"selector"];
  if (![selector isKindOfClass:NSString.class] || selector.length == 0) {
    reply(nil, -32602, @"selector must be a nonempty CSS selector string");
    return;
  }
  if (@available(macOS 11.0, *)) {
    NSString *source =
        @"let element; try { element = document.querySelector(selector); } "
        @"catch (_) { return {error:'syntax'}; }"
        @"if (!element) return {error:'missing'}; const r = "
        @"element.getBoundingClientRect();"
        @"return "
        @"{rect:{x:r.x,y:r.y,width:r.width,height:r.height},viewport:{width:"
        @"innerWidth,height:innerHeight}};";
    // Argument passing avoids interpolating selectors into executable script.
    // The isolated world also avoids page overrides of DOM measurement APIs.
    [view callAsyncJavaScript:source
                    arguments:@{@"selector" : selector}
                      inFrame:nil
               inContentWorld:[WKContentWorld worldWithName:@"TurfScreenshot"]
            completionHandler:^(id value, NSError *error) {
              if (error) {
                reply(nil, -32002, error.localizedDescription);
                return;
              }
              if (![value isKindOfClass:NSDictionary.class]) {
                reply(nil, -32002, @"Could not measure screenshot selector");
                return;
              }
              if ([value[@"error"] isEqual:@"syntax"]) {
                reply(@{@"selector" : selector}, -32602,
                      [NSString stringWithFormat:@"Invalid CSS selector: %@",
                                                 selector]);
                return;
              }
              if ([value[@"error"] isEqual:@"missing"]) {
                reply(@{@"selector" : selector}, -32004,
                      [NSString
                          stringWithFormat:@"No element matches selector: %@",
                                           selector]);
                return;
              }
              NSRect measured, region;
              NSDictionary *viewport = value[@"viewport"];
              if (!snapshotRect(value[@"rect"], &measured) ||
                  ![viewport isKindOfClass:NSDictionary.class] ||
                  !automationNumber(viewport[@"width"]) ||
                  !automationNumber(viewport[@"height"]) ||
                  [viewport[@"width"] doubleValue] <= 0 ||
                  [viewport[@"height"] doubleValue] <= 0) {
                reply(nil, -32602,
                      @"Selected element has no positive screenshot area");
                return;
              }
              // DOM coordinates are CSS viewport units; normally these ratios
              // are 1.
              double sx = bounds.size.width / [viewport[@"width"] doubleValue];
              double sy =
                  bounds.size.height / [viewport[@"height"] doubleValue];
              measured.origin.x *= sx;
              measured.origin.y *= sy;
              measured.size.width *= sx;
              measured.size.height *= sy;
              if (!clipSnapshotRect(measured, padding, bounds.size, &region)) {
                reply(nil, -32602,
                      @"Selected element has no viewport intersection after "
                      @"padding");
                return;
              }
              TurfScreenshotReply checkedReply = ^(id image, NSInteger code,
                                                   NSString *message) {
                if (code) {
                  reply(image, code, message);
                  return;
                }
                // A snapshot crosses the WebKit process boundary. Detect
                // geometry changes across that interval rather than promising a
                // DOM freeze.
                [view callAsyncJavaScript:source
                                arguments:@{@"selector" : selector}
                                  inFrame:nil
                           inContentWorld:[WKContentWorld
                                              worldWithName:@"TurfScreenshot"]
                        completionHandler:^(id after, NSError *checkError) {
                          if (checkError || !valid() ||
                              !NSEqualRects(view.bounds, bounds) ||
                              ![after isEqual:value]) {
                            reply(@{@"selector" : selector}, -32004,
                                  [NSString stringWithFormat:
                                                @"Selector or viewport changed "
                                                @"during screenshot; retry: %@",
                                                selector]);
                          } else
                            reply(image, 0, nil);
                        }];
              };
              turfCaptureRegion(view, region, NO, bounds, maxPNG, maxPixels,
                                valid, checkedReply);
            }];
  } else
    reply(nil, -32000, @"Selector screenshots require macOS 11 or newer");
}

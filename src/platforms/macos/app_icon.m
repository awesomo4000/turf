// SPDX-License-Identifier: MPL-2.0
// Copyright (c) 2026 awesomo4000
#import <Cocoa/Cocoa.h>

// The executable owns its icon; the embedded library does not change host branding.
bool TurfSetApplicationIcon(const void *bytes, size_t length) {
    @autoreleasepool {
        NSData *data = [NSData dataWithBytes:bytes length:length];
        NSImage *image = [[NSImage alloc] initWithData:data];
        if (!NSApp || !image.isValid) return false;
        NSApp.applicationIconImage = image;
        return true;
    }
}

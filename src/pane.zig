// SPDX-License-Identifier: MPL-2.0
//! Host-owned panes. The C ABI is also available to non-Zig hosts.
//! macOS only for now; the existing Window API remains portable.
const builtin = @import("builtin");
pub const supported = builtin.os.tag == .macos;
// Explicit C ABI declarations, checked by the native C/Zig consumer fixture.
pub const c = struct {
    pub const TurfPane = opaque {};
    pub const TurfPaneRect = extern struct { x: f64, y: f64, width: f64, height: f64 };
    pub const TurfPaneEvent = extern struct {
        kind: u32,
        status: u32,
        request_id: u64,
        document_id: u64,
        text: [*:0]const u8,
    };
    pub const TurfPaneWake = ?*const fn (?*anyopaque) callconv(.c) void;
    pub const TURF_PANE_OK = 0;
    pub const TURF_PANE_INVALID = 1;
    pub const TURF_PANE_WRONG_THREAD = 2;
    pub const TURF_PANE_CLOSED = 3;
    pub const TURF_PANE_BUSY = 4;
    pub const TURF_PANE_UNSUPPORTED = 5;
    pub const TURF_PANE_LOADED = 1;
    pub const TURF_PANE_NAVIGATION_FAILED = 2;
    pub const TURF_PANE_PROCESS_TERMINATED = 3;
    pub const TURF_PANE_EVALUATED = 4;
    pub const TURF_PANE_SUCCESS = 0;
    pub const TURF_PANE_CANCELLED = 1;
    pub const TURF_PANE_STALE = 2;
    pub const TURF_PANE_SCRIPT_ERROR = 3;
    pub const TURF_PANE_RESULT_ERROR = 4;
    pub const TURF_PANE_TIMEOUT = 5;
    pub const TURF_PANE_PROCESS_ERROR = 6;
    pub const TURF_PANE_NATIVE_ERROR = 7;
    pub extern fn turf_pane_abi_version() u32;
    pub extern fn turf_pane_create(?*anyopaque, TurfPaneRect, TurfPaneWake, ?*anyopaque, *?*TurfPane) c_int;
    pub extern fn turf_pane_attach(*TurfPane, ?*anyopaque, TurfPaneRect) c_int;
    pub extern fn turf_pane_detach(*TurfPane) c_int;
    pub extern fn turf_pane_set_rect(*TurfPane, TurfPaneRect) c_int;
    pub extern fn turf_pane_set_visible(*TurfPane, c_int) c_int;
    pub extern fn turf_pane_load_html(*TurfPane, [*:0]const u8) c_int;
    pub extern fn turf_pane_load_url(*TurfPane, [*:0]const u8) c_int;
    pub extern fn turf_pane_evaluate(*TurfPane, u64, [*:0]const u8, u32) c_int;
    pub extern fn turf_pane_cancel(*TurfPane, u64) c_int;
    pub extern fn turf_pane_poll(*TurfPane, *TurfPaneEvent, *c_int) c_int;
    pub extern fn turf_pane_lost_events(*TurfPane, *u64) c_int;
    pub extern fn turf_pane_close(*TurfPane) c_int;
    pub extern fn turf_pane_destroy(*TurfPane) c_int;
};
pub const Rect = c.TurfPaneRect;
pub const Event = c.TurfPaneEvent;
pub const Wake = c.TurfPaneWake;
pub const Error = error{ InvalidArgument, WrongThread, Closed, Busy, Unsupported, NativeFailure };
fn check(status: c_int) Error!void {
    return switch (status) {
        c.TURF_PANE_OK => {},
        c.TURF_PANE_INVALID => error.InvalidArgument,
        c.TURF_PANE_WRONG_THREAD => error.WrongThread,
        c.TURF_PANE_CLOSED => error.Closed,
        c.TURF_PANE_BUSY => error.Busy,
        c.TURF_PANE_UNSUPPORTED => error.Unsupported,
        else => error.NativeFailure,
    };
}
pub const Pane = struct {
    handle: *c.TurfPane,
    pub fn create(parent: *anyopaque, rect: Rect, wake: Wake, context: ?*anyopaque) Error!Pane {
        if (!supported) return error.Unsupported;
        var out: ?*c.TurfPane = null;
        try check(c.turf_pane_create(parent, rect, wake, context, &out));
        return .{ .handle = out orelse return error.NativeFailure };
    }
    pub fn destroy(self: *Pane) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_destroy(self.handle));
        self.* = undefined;
    }
    pub fn close(self: Pane) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_close(self.handle));
    }
    pub fn attach(self: Pane, parent: *anyopaque, rect: Rect) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_attach(self.handle, parent, rect));
    }
    pub fn detach(self: Pane) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_detach(self.handle));
    }
    pub fn setRect(self: Pane, rect: Rect) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_set_rect(self.handle, rect));
    }
    pub fn setVisible(self: Pane, visible: bool) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_set_visible(self.handle, @intFromBool(visible)));
    }
    pub fn loadHtml(self: Pane, html: [:0]const u8) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_load_html(self.handle, html));
    }
    pub fn loadUrl(self: Pane, url: [:0]const u8) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_load_url(self.handle, url));
    }
    pub fn evaluate(self: Pane, id: u64, js: [:0]const u8, timeout_ms: u32) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_evaluate(self.handle, id, js, timeout_ms));
    }
    pub fn cancel(self: Pane, id: u64) Error!void {
        if (!supported) return error.Unsupported;
        try check(c.turf_pane_cancel(self.handle, id));
    }
    /// Event text is borrowed until the next successful poll or destroy.
    pub fn poll(self: Pane) Error!?Event {
        if (!supported) return error.Unsupported;
        var event: Event = undefined;
        var has: c_int = 0;
        try check(c.turf_pane_poll(self.handle, &event, &has));
        return if (has != 0) event else null;
    }
    pub fn lostEvents(self: Pane) Error!u64 {
        if (!supported) return error.Unsupported;
        var count: u64 = 0;
        try check(c.turf_pane_lost_events(self.handle, &count));
        return count;
    }
};

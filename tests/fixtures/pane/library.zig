// SPDX-License-Identifier: MPL-2.0
const turf = @import("turf");
const api = turf.pane;
pub export fn TestZigPane(parent: *anyopaque, rect_size: usize, event_size: usize, image_size: usize) c_int {
    if (rect_size != @sizeOf(api.Rect) or event_size != @sizeOf(api.Event) or image_size != @sizeOf(api.c.TurfPaneImage)) return 1;
    exercise(parent) catch return 2;
    return 0;
}
pub export fn TestZigCapture(handle: *api.c.TurfPane, id: u64) c_int {
    const pane = api.Pane{ .handle = handle };
    var image = pane.takeCapture(id) catch return 1;
    defer image.deinit();
    const png = image.png();
    if (png.len < 8 or png[0] != 137 or png[1] != 'P' or image.info.width == 0 or image.info.region.width <= 0) return 2;
    return 0;
}
fn exercise(parent: *anyopaque) !void {
    var pane = try api.Pane.create(parent, .{ .x = 0, .y = 0, .width = 200, .height = 100 }, null, null);
    defer pane.destroy() catch @panic("destroy failed");
    try pane.setVisible(false);
    try pane.setRect(.{ .x = 1, .y = 2, .width = 201, .height = 101 });
    try pane.detach();
    try pane.attach(parent, .{ .x = 0, .y = 0, .width = 200, .height = 100 });
    try pane.loadHtml("<title>zig consumer</title>");
    try pane.loadUrl("about:blank");
    try pane.evaluate(123, "42", 3000);
    try pane.cancel(123);
    const result = (try pane.poll()) orelse return error.NoResult;
    if (result.request_id != 123 or result.status != api.c.TURF_PANE_CANCELLED) return error.BadResult;
    if (try pane.lostEvents() != 0) return error.LostEvents;
    try pane.capture(124, "{}", 3000);
    try pane.cancel(124);
    const cancelled = (try pane.poll()) orelse return error.NoCapture;
    if (cancelled.kind != api.c.TURF_PANE_CAPTURED or cancelled.status != api.c.TURF_PANE_CANCELLED) return error.BadCapture;
    try pane.close();
}

extern fn TestPaneLifecycle() c_int;
pub fn main() void {
    if (TestPaneLifecycle() != 0) @panic("pane lifecycle failed");
}

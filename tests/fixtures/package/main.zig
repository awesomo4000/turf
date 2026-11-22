const std = @import("std");
const turf = @import("turf");

pub fn main(init: std.process.Init) !void {
    var args = try std.process.Args.Iterator.initAllocator(init.minimal.args, init.gpa);
    defer args.deinit();
    _ = args.next();
    // No arguments: link validation without opening a native window.
    const endpoint = args.next() orelse return;
    var queue = turf.MessageQueue.init(init.gpa);
    defer queue.deinit();
    var window = try turf.Window.init(init.gpa, .{
        .title = "Package consumer",
        .geometry = .{ .x = 0, .y = 0, .width = 640, .height = 480 },
        .no_focus = true,
        .start_hidden = true,
    }, &queue);
    defer window.deinit();
    window.createWindow();
    window.loadString("<html><title>Package consumer</title><body>consumer ready</body></html>");
    window.startMessagePump(10);
    try window.startAutomationWithOptions(endpoint, .{ .background = true });
    defer window.stopAutomation();
    try window.run();
}

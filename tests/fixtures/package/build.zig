const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("turf", .{ .target = target, .optimize = optimize });
    const module = b.createModule(.{
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });
    module.addImport("turf", dep.module("turf"));
    const exe = b.addExecutable(.{ .name = "turf-package-consumer", .root_module = module });
    b.installArtifact(exe);
    if (target.result.os.tag == .windows) {
        b.getInstallStep().dependOn(&b.addInstallBinFile(dep.namedLazyPath("webview2-loader"), "WebView2Loader.dll").step);
    }
}

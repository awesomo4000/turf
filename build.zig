// SPDX-License-Identifier: MPL-2.0
// Copyright (c) 2025-2026 awesomo4000

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const target_os = target.result.os.tag;
    const macos_sdk = b.option([]const u8, "macos-sdk", "Path to a macOS SDK for cross-compilation");

    const coverage_objects = b.option([]const u8, "macos-coverage-objects", "Directory of the Apple Clang coverage bridge (tools/coverage-macos.py)");
    if (coverage_objects != null and target_os != .macos) @panic("macOS coverage objects require a macOS target");

    // A standalone client module for embedders and scripts, without GUI dependencies.
    const client_mod = b.addModule("turfctl", .{
        .root_source_file = b.path("src/turfctl/client.zig"),
        .target = target,
        .optimize = optimize,
    });
    const ctl_mod = b.createModule(.{
        .root_source_file = b.path("src/turfctl/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    ctl_mod.addImport("turfctl", client_mod);
    const ctl = b.addExecutable(.{ .name = "turfctl", .root_module = ctl_mod });
    const install_ctl = b.addInstallArtifact(ctl, .{});
    b.getInstallStep().dependOn(&install_ctl.step);
    b.step("turfctl", "Build only the standalone automation client").dependOn(&install_ctl.step);
    const client_example_mod = b.createModule(.{
        .root_source_file = b.path("tests/fixtures/turfctl/library.zig"),
        .target = target,
        .optimize = optimize,
    });
    client_example_mod.addImport("turfctl", client_mod);
    const client_example = b.addExecutable(.{ .name = "turfctl-library-test", .root_module = client_example_mod });
    const install_example = b.addInstallArtifact(client_example, .{});
    const client_integration = b.step("test-turfctl-build", "Build client and library integration fixture");
    client_integration.dependOn(&install_example.step);
    client_integration.dependOn(&install_ctl.step);
    const client_tests = b.addTest(.{ .root_module = client_mod });
    const run_client_tests = b.addRunArtifact(client_tests);
    b.step("test-turfctl", "Test the standalone automation client").dependOn(&run_client_tests.step);

    // Separate native pane artifact for C/FFI hosts that own their window/loop.
    if (target_os == .macos) {
        const pane_mod = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true });
        addMacOSSDK(b, pane_mod, macos_sdk);
        pane_mod.addCSourceFile(.{ .file = b.path("src/platforms/macos/pane.m"), .flags = &.{ "-fobjc-arc", "-Wall", "-Wextra" } });
        for ([_][]const u8{ "Cocoa", "WebKit" }) |framework| pane_mod.linkFramework(framework, .{});
        const pane_lib = b.addLibrary(.{ .name = "turf-pane", .linkage = .dynamic, .root_module = pane_mod });
        const install_pane = b.addInstallArtifact(pane_lib, .{});
        b.getInstallStep().dependOn(&install_pane.step);
        const header = b.addInstallHeaderFile(b.path("include/turf_pane.h"), "turf_pane.h");
        b.getInstallStep().dependOn(&header.step);
        const pane_step = b.step("pane", "Build the macOS host-owned pane C ABI");
        pane_step.dependOn(&install_pane.step);
        pane_step.dependOn(&header.step);
    }

    // Public window module owns its native sources and link dependencies.
    const libturf = b.addModule("turf", .{
        .root_source_file = b.path("src/turf.zig"),
        .target = target,
        .optimize = optimize,
    });

    libturf.addIncludePath(b.path("include"));

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    exe_mod.addImport("turf", libturf);

    const lib = b.addLibrary(.{
        .linkage = .static,
        .name = "turf",
        .root_module = libturf,
    });

    // Platform-specific library linking
    switch (target_os) {
        .macos => {
            addMacOSSDK(b, libturf, macos_sdk);
            for ([_][]const u8{ "Cocoa", "WebKit", "CoreGraphics" }) |framework| libturf.linkFramework(framework, .{});
            addMacOSBridge(b, libturf, coverage_objects);
            libturf.addCSourceFile(.{ .file = b.path("src/platforms/macos/pane.m"), .flags = &.{ "-fobjc-arc", "-Wall", "-Wextra" } });
            libturf.link_libc = true;
        },
        .linux => {
            libturf.addCSourceFile(.{
                .file = b.path("src/platforms/linux/automation.c"),
                .flags = &.{ "-std=c11", "-Wall", "-Wextra" },
            });
            libturf.linkSystemLibrary("x11", .{});
            libturf.linkSystemLibrary("dl", .{});
            libturf.linkSystemLibrary("gtk4", .{});
            libturf.linkSystemLibrary("webkitgtk-6.0", .{});
            libturf.linkSystemLibrary("javascriptcoregtk-6.0", .{});
            libturf.link_libc = true;
        },
        .windows => {
            libturf.addCSourceFile(.{ .file = b.path("src/platforms/windows/screenshot.c"), .flags = &.{ "-std=c11", "-Wall", "-Wextra" } });
            libturf.addCSourceFile(.{
                .file = b.path("src/platforms/windows/automation_transport.c"),
                .flags = &.{ "-std=c11", "-Wall", "-Wextra" },
            });
            const arch_dir = windowsArchDir(target.result.cpu.arch);
            libturf.addLibraryPath(b.path(b.fmt("src/platforms/windows/lib/{s}", .{arch_dir})));
            libturf.linkSystemLibrary("WebView2Loader", .{});
            for ([_][]const u8{ "shell32", "shlwapi", "gdi32" }) |name| libturf.linkSystemLibrary(name, .{});
            b.addNamedLazyPath("webview2-loader", b.path(b.fmt("src/platforms/windows/lib/{s}/WebView2Loader.dll", .{arch_dir})));
            libturf.linkSystemLibrary("advapi32", .{});
            libturf.linkSystemLibrary("ole32", .{});
            libturf.linkSystemLibrary("user32", .{});
            libturf.link_libc = true;
        },
        else => {
            std.debug.panic(
                "Unsupported operating system: {s}\n",
                .{@tagName(target_os)},
            );
        },
    }

    b.installArtifact(lib);

    const exe = b.addExecutable(.{
        .name = "turf",
        .root_module = exe_mod,
    });

    if (coverage_objects != null) exe.rdynamic = true;

    // Application branding belongs only to the standalone executable.
    if (target_os == .macos) {
        addMacOSSDK(b, exe_mod, macos_sdk);
        exe_mod.addCSourceFile(.{
            .file = b.path("src/platforms/macos/app_icon.m"),
            .flags = &.{"-fobjc-arc"},
        });
    }

    b.installArtifact(exe);

    // Copy WebView2Loader.dll to output directory on Windows
    if (target_os == .windows) {
        const arch_dir = windowsArchDir(target.result.cpu.arch);
        const dll_path = b.fmt("src/platforms/windows/lib/{s}/WebView2Loader.dll", .{arch_dir});
        const install_dll = b.addInstallBinFile(b.path(dll_path), "WebView2Loader.dll");
        b.getInstallStep().dependOn(&install_dll.step);
    }

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());

    run_cmd.addPassthruArgs();

    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);

    // Main demo
    const demo_mod = b.createModule(.{
        .root_source_file = b.path("src/demo.zig"),
        .target = target,
        .optimize = optimize,
    });

    const demo = b.addExecutable(.{
        .name = "demo",
        .root_module = demo_mod,
    });

    demo_mod.addImport("turf", libturf);
    if (coverage_objects != null) demo.rdynamic = true;

    b.installArtifact(demo);

    const run_demo_cmd = b.addRunArtifact(demo);
    run_demo_cmd.step.dependOn(b.getInstallStep());
    const run_demo_step = b.step(
        "run-demo",
        "Run the demo",
    );
    run_demo_step.dependOn(&run_demo_cmd.step);

    // A real consumer of the public API, separate from the Turf CLI.
    if (target_os == .macos) {
        const embedder_mod = b.createModule(.{
            .root_source_file = b.path("tests/fixtures/embedder/lifecycle.zig"),
            .target = target,
            .optimize = optimize,
        });
        embedder_mod.addImport("turf", libturf);
        const embedder = b.addExecutable(.{ .name = "embedder-lifecycle", .root_module = embedder_mod });
        addMacOSSDK(b, embedder_mod, macos_sdk);
        embedder_mod.addCSourceFile(.{ .file = b.path("tests/fixtures/embedder/control.m"), .flags = &.{"-fobjc-arc"} });
        embedder_mod.link_libc = true;
        const install_embedder = b.addInstallArtifact(embedder, .{});
        b.step("test-embedder-build", "Build the macOS embedder lifecycle fixture").dependOn(&install_embedder.step);
    }

    if (target_os == .macos) {
        const pane_test_mod = b.createModule(.{ .root_source_file = b.path("tests/fixtures/pane/library.zig"), .target = target, .optimize = optimize });
        pane_test_mod.link_libc = true;
        pane_test_mod.addImport("turf", libturf);
        addMacOSSDK(b, pane_test_mod, macos_sdk);
        pane_test_mod.addCSourceFile(.{ .file = b.path("tests/pane_lifecycle_macos.m"), .flags = &.{ "-fobjc-arc", "-Wall", "-Wextra", "-DTURF_PANE_ZIG_TEST" } });
        const pane_test = b.addExecutable(.{ .name = "pane-lifecycle", .root_module = pane_test_mod });
        const install_test = b.addInstallArtifact(pane_test, .{});
        b.step("test-pane-build", "Build host-owned pane C/Zig lifecycle tests").dependOn(&install_test.step);
    }

    // Test configuration
    const lib_unit_tests = b.addTest(.{
        .root_module = libturf,
    });

    const run_lib_unit_tests = b.addRunArtifact(lib_unit_tests);

    // Isolated shared-code fuzzing needs no native frameworks or GUI session.
    const fuzz_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/common.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    const run_fuzz = b.addRunArtifact(fuzz_tests);
    b.step("fuzz", "Fuzz queue/message properties; use --fuzz=10000 for a bounded run").dependOn(&run_fuzz.step);

    const tests_step = b.step("test", "Run unit tests");
    tests_step.dependOn(&run_client_tests.step);
    tests_step.dependOn(&run_lib_unit_tests.step);
}

fn windowsArchDir(arch: std.Target.Cpu.Arch) []const u8 {
    return switch (arch) {
        .x86_64 => "windows-x86_64",
        .aarch64 => "windows-aarch64",
        .x86 => "windows-x86",
        else => @panic("Unsupported Windows architecture"),
    };
}

// Zig does not automatically discover SDK paths when cross-compiling macOS.
fn addMacOSSDK(b: *std.Build, module: *std.Build.Module, sdk_path: ?[]const u8) void {
    if (sdk_path) |sdk| {
        module.addSystemFrameworkPath(b.graph.cwdRelativePath(b.pathJoin(&.{ sdk, "System/Library/Frameworks" })));
        module.addSystemIncludePath(b.graph.cwdRelativePath(b.pathJoin(&.{ sdk, "usr/include" })));
        module.addLibraryPath(b.graph.cwdRelativePath(b.pathJoin(&.{ sdk, "usr/lib" })));
    }
}

// The coverage bridge is linked by Apple Clang with its matching profiling runtime.
// Ordinary builds continue to compile the bridge with Zig's bundled Clang.
fn addMacOSBridge(b: *std.Build, module: *std.Build.Module, coverage_objects: ?[]const u8) void {
    if (coverage_objects) |directory| {
        module.addLibraryPath(b.graph.cwdRelativePath(directory));
        module.addRPath(b.graph.cwdRelativePath(directory));
        module.linkSystemLibrary("turf_coverage_bridge", .{});
    } else {
        for ([_][]const u8{ "cocoa_bridge.m", "automation.m" }) |name| {
            module.addCSourceFile(.{ .file = b.path(b.fmt("src/platforms/macos/{s}", .{name})), .flags = &.{"-fobjc-arc"} });
        }
    }
}

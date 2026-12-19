const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "autism-wm",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });

    exe.root_module.linkSystemLibrary("X11", .{});

    exe.root_module.linkSystemLibrary("cairo", .{});
    b.installArtifact(exe);
    const search = b.addExecutable(.{ .name = "autism-search", .root_module = b.createModule(.{ .root_source_file = b.path("src/search.zig"), .target = target, .optimize = optimize, .link_libc = true }) });
    search.root_module.linkSystemLibrary("gtk+-3.0", .{});
    search.root_module.linkSystemLibrary("gio-2.0", .{});
    b.installArtifact(search);
    const ai = b.addExecutable(.{ .name = "autism-ai", .root_module = b.createModule(.{ .root_source_file = b.path("src/ai.zig"), .target = target, .optimize = optimize, .link_libc = true }) });
    b.installArtifact(ai);
}

const std = @import("std");

/// Deletes the currently running executable (immediate on Unix).
pub fn selfDelete(_: ?std.mem.Allocator) !void {
    var pathbuf: [std.fs.max_path_bytes]u8 = undefined;
    const exe = try std.fs.selfExePath(&pathbuf);
    try std.posix.unlink(try std.fs.realpath(exe, &pathbuf));
}

/// Same as `selfDelete` on Unix (exclude path is ignored).
pub fn selfDeleteExcludingPath(_: ?std.mem.Allocator, _: []const u8) !void {
    return selfDelete(null);
}

/// Replaces the running executable with the file at `new_exe`.
pub fn selfReplace(allocator: std.mem.Allocator, new_exe: []const u8) !void {
    var pathbuf: [std.fs.max_path_bytes]u8 = undefined;
    const self_raw = try std.fs.selfExePath(&pathbuf);
    const current_exe = try std.fs.realpathAlloc(allocator, self_raw);
    defer allocator.free(current_exe);

    const new_exe_abs = try std.fs.realpathAlloc(allocator, new_exe);
    defer allocator.free(new_exe_abs);

    const stat = blk: {
        const f = try std.fs.openFileAbsolute(current_exe, .{});
        defer f.close();
        break :blk try f.stat();
    };
    const old_mode = stat.mode;

    const parent_dir_path = std.fs.path.dirname(current_exe) orelse return error.UnexpectedNoParentDir;

    const exe_basename = std.fs.path.basename(current_exe);
    const temp_name = try std.fmt.allocPrint(
        allocator,
        ".{s}.__temp__{d}",
        .{ exe_basename, std.time.timestamp() },
    );
    defer allocator.free(temp_name);

    const temp_path = try std.fs.path.join(allocator, &.{ parent_dir_path, temp_name });
    defer allocator.free(temp_path);

    try std.fs.copyFileAbsolute(new_exe_abs, temp_path, .{});
    errdefer std.fs.deleteFileAbsolute(temp_path) catch {};

    const temp_file = try std.fs.openFileAbsolute(temp_path, .{});
    defer temp_file.close();
    try temp_file.chmod(old_mode);

    try std.posix.rename(temp_path, current_exe);
}

pub fn selfDeleteInit(_: ?std.mem.Allocator) void {}

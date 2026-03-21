//! Self-uninstall: remove the running executable. Semantics match `replace` (immediate on Unix, deferred helper on Windows).
const std = @import("std");
const replace = @import("replace.zig");

pub const Error = replace.Error;

/// On Windows, call at the start of `main` (same as `replace.init`).
pub fn init(allocator: ?std.mem.Allocator) void {
    replace.init(allocator);
}

/// Remove this executable from disk. Exit the process soon after on Windows so deletion can finish.
pub fn selfUninstall(allocator: ?std.mem.Allocator) Error!void {
    return replace.selfDelete(allocator);
}

/// Like `selfUninstall`, but temporary helper files are not placed under `exclude_path` (Windows only).
pub fn selfUninstallExcludingPath(allocator: ?std.mem.Allocator, exclude_path: []const u8) Error!void {
    return replace.selfDeleteExcludingPath(allocator, exclude_path);
}

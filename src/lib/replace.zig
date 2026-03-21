//! Replace or remove the running executable (platform-specific; see `uninstall` for removal-only API).
const std = @import("std");
const builtin = @import("builtin");

const impl = switch (builtin.os.tag) {
    .linux, .macos, .freebsd, .openbsd, .netbsd, .dragonfly => @import("replace_unix.zig"),
    .windows => @import("replace_windows.zig"),
    else => @compileError("self_update: unsupported operating system for replace/uninstall"),
};

pub const Error = error{
    HooksNotRegistered,
    NoAllocator,
    NoParentForExcludePath,
    UnexpectedNoParentDir,
    CannotOpenTempExe,
    CannotDuplicateHandle,
    CannotSpawnTempExe,
    InvalidSelfDeleteArgs,
    WaitFailed,
} || std.fs.File.OpenError || std.fs.CopyFileError || std.fs.Dir.RenameError || std.fs.Dir.DeleteFileError || std.mem.Allocator.Error;

/// On Windows, call this at the very beginning of `main` before any self-replace or self-delete.
/// No-op on other platforms.
pub fn init(allocator: ?std.mem.Allocator) void {
    impl.selfDeleteInit(allocator);
}

/// Replace the running executable with the file at `new_exe_path`. On Windows, `init` must run first.
pub fn selfReplace(allocator: std.mem.Allocator, new_exe_path: []const u8) Error!void {
    return impl.selfReplace(allocator, new_exe_path);
}

/// Schedule deletion of the running executable. On Windows, `init` must run first and `allocator` is required.
pub fn selfDelete(allocator: ?std.mem.Allocator) Error!void {
    return impl.selfDelete(allocator);
}

/// Like `selfDelete`, but avoids placing temporary files under `exclude_path` on Windows.
pub fn selfDeleteExcludingPath(allocator: ?std.mem.Allocator, exclude_path: []const u8) Error!void {
    return impl.selfDeleteExcludingPath(allocator, exclude_path);
}

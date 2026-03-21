const std = @import("std");

pub const ArchiveKind = enum {
    plain,
    tar,
    tar_gz,
    zip,
};

pub const Error = error{
    UnsupportedArchive,
    BinaryNotFoundInArchive,
    BadRelativePath,
};

/// Guess archive kind from a file path (extension-based).
pub fn detectKind(path: []const u8) ArchiveKind {
    const base = std.fs.path.basename(path);
    const ext = std.fs.path.extension(base);
    const stem = if (ext.len > 0) base[0 .. base.len - ext.len] else base;
    const stem_ext = std.fs.path.extension(stem);

    if (std.ascii.eqlIgnoreCase(ext, ".zip")) return .zip;
    if (std.ascii.eqlIgnoreCase(ext, ".tar")) return .tar;
    if (std.ascii.eqlIgnoreCase(ext, ".tgz")) return .tar_gz;
    if (std.ascii.eqlIgnoreCase(ext, ".gz") and std.ascii.eqlIgnoreCase(stem_ext, ".tar")) return .tar_gz;
    return .plain;
}

fn normalizeArchiveSubpath(path: []const u8) Error![]const u8 {
    if (path.len == 0) return error.BadRelativePath;
    if (std.fs.path.isAbsolute(path)) return error.BadRelativePath;
    var it = std.mem.splitScalar(u8, path, '/');
    while (it.next()) |part| {
        if (std.mem.eql(u8, part, "..")) return error.BadRelativePath;
    }
    return path;
}

fn copyReaderToWriter(inf: std.fs.File, outf: std.fs.File) !void {
    var b1: [65536]u8 = undefined;
    var b2: [65536]u8 = undefined;
    var ir = inf.reader(&b1);
    var ow = outf.writer(&b2);
    _ = try ir.interface.streamRemaining(&ow.interface);
    try ow.interface.flush();
}

/// Extract `archive_abs` into `dest_dir`. For `plain`, writes one file using `dest_basename` (or the source basename).
pub fn extractArchive(
    archive_abs: []const u8,
    dest_dir: std.fs.Dir,
    kind: ArchiveKind,
    strip_components: u32,
    dest_basename: []const u8,
) !void {
    switch (kind) {
        .plain => {
            const name = if (dest_basename.len > 0) dest_basename else std.fs.path.basename(archive_abs);
            _ = try normalizeArchiveSubpath(name);
            const inf = try std.fs.openFileAbsolute(archive_abs, .{});
            defer inf.close();
            const outf = try dest_dir.createFile(name, .{});
            defer outf.close();
            try copyReaderToWriter(inf, outf);
        },
        .tar => {
            const f = try std.fs.openFileAbsolute(archive_abs, .{});
            defer f.close();
            var rbuf: [65536]u8 = undefined;
            var fr = f.reader(&rbuf);
            try std.tar.pipeToFileSystem(dest_dir, &fr.interface, .{ .strip_components = strip_components });
        },
        .tar_gz => {
            const f = try std.fs.openFileAbsolute(archive_abs, .{});
            defer f.close();
            var rbuf: [65536]u8 = undefined;
            var fr = f.reader(&rbuf);
            var gzip_window: [std.compress.flate.max_window_len]u8 = undefined;
            var dec = std.compress.flate.Decompress.init(&fr.interface, .gzip, &gzip_window);
            try std.tar.pipeToFileSystem(dest_dir, &dec.reader, .{ .strip_components = strip_components });
        },
        .zip => {
            const f = try std.fs.openFileAbsolute(archive_abs, .{});
            defer f.close();
            var rbuf: [65536]u8 = undefined;
            var fr = f.reader(&rbuf);
            try std.zip.extract(dest_dir, &fr, .{});
        },
    }
}

/// Copy `relative_path` inside `dest_dir` to `output_abs` (used after `extractArchive`).
pub fn copyExtractedFile(
    dest_dir: std.fs.Dir,
    relative_path: []const u8,
    output_abs: []const u8,
) !void {
    const rel = try normalizeArchiveSubpath(relative_path);
    const inf = dest_dir.openFile(rel, .{}) catch return error.BinaryNotFoundInArchive;
    defer inf.close();
    const outf = try std.fs.createFileAbsolute(output_abs, .{ .truncate = true });
    defer outf.close();
    try copyReaderToWriter(inf, outf);
}

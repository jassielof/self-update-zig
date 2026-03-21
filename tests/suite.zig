const std = @import("std");
const su = @import("self_update");

test "extract tar and copyExtractedFile" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const a = std.testing.allocator;

    var aw = std.Io.Writer.Allocating.init(a);
    defer aw.deinit();
    var tarw: std.tar.Writer = .{ .underlying_writer = &aw.writer, .prefix = "", .mtime_now = 0 };
    try tarw.writeFileBytes("rel/myapp.exe", "PAYLOAD", .{});

    const blob = try aw.toOwnedSlice();
    defer a.free(blob);

    try tmp.dir.writeFile(.{ .sub_path = "a.tar", .data = blob });

    try tmp.dir.makePath("out");
    var out_dir = try tmp.dir.openDir("out", .{});
    defer out_dir.close();

    const abs_base = try tmp.dir.realpathAlloc(a, ".");
    defer a.free(abs_base);
    const arc = try std.fs.path.join(a, &.{ abs_base, "a.tar" });
    defer a.free(arc);

    try su.extract.extractArchive(arc, out_dir, .tar, 0, "");

    const out_copy = try std.fs.path.join(a, &.{ abs_base, "out", "copied.exe" });
    defer a.free(out_copy);

    try su.extract.copyExtractedFile(out_dir, "rel/myapp.exe", out_copy);

    const f = try std.fs.openFileAbsolute(out_copy, .{});
    defer f.close();
    var buf: [32]u8 = undefined;
    const n = try f.readAll(&buf);
    try std.testing.expectEqualStrings("PAYLOAD", buf[0..n]);
}

test "github pickBestUpgrade chooses newest compatible" {
    const a1 = [_]su.github.Asset{.{ .name = "p-windows-x86_64.zip", .download_url = "http://a" }};
    const a2 = [_]su.github.Asset{.{ .name = "p-windows-x86_64.zip", .download_url = "http://b" }};
    const releases = [_]su.github.Release{
        .{ .tag_name = "v1.0.1", .name = null, .draft = false, .prerelease = false, .assets = a1[0..] },
        .{ .tag_name = "v1.0.2", .name = null, .draft = false, .prerelease = false, .assets = a2[0..] },
    };

    const p = su.github.pickBestUpgrade(&releases, "1.0.0", "x86_64", false);
    try std.testing.expect(p != null);
    try std.testing.expectEqual(@as(usize, 1), p.?.release_index);
    try std.testing.expectEqual(@as(usize, 0), p.?.asset_index);
}

test "uninstall re-exports init" {
    su.uninstall.init(null);
}

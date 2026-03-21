const std = @import("std");

pub const FetchError = std.http.Client.FetchError || std.fs.File.CreateError || error{HttpNotSuccess};

pub fn fetchUrl(
    allocator: std.mem.Allocator,
    client: *std.http.Client,
    url: []const u8,
    extra_headers: []const std.http.Header,
) FetchError![]u8 {
    var aw = std.Io.Writer.Allocating.init(allocator);
    defer aw.deinit();

    const fetch_result = try client.fetch(.{
        .location = .{ .url = url },
        .response_writer = &aw.writer,
        .headers = .{
            .user_agent = .{ .override = "self_update_zig/0.0.0" },
        },
        .extra_headers = extra_headers,
    });

    if (fetch_result.status.class() != .success) return error.HttpNotSuccess;

    return try aw.toOwnedSlice(allocator);
}

pub fn downloadUrlToFileAbsolute(
    client: *std.http.Client,
    url: []const u8,
    extra_headers: []const std.http.Header,
    dest_abs: []const u8,
) FetchError!void {
    const f = try std.fs.createFileAbsolute(dest_abs, .{ .truncate = true });
    defer f.close();

    var wbuf: [65536]u8 = undefined;
    var fw = f.writer(&wbuf);

    const fetch_result = try client.fetch(.{
        .location = .{ .url = url },
        .response_writer = &fw.interface,
        .headers = .{
            .user_agent = .{ .override = "self_update_zig/0.0.0" },
        },
        .extra_headers = extra_headers,
    });

    if (fetch_result.status.class() != .success) return error.HttpNotSuccess;
    try fw.interface.flush();
}

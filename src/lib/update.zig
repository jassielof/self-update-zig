//! Check GitHub releases, download a matching asset, extract, and replace the running executable.
const std = @import("std");
const replace = @import("replace.zig");
const extract = @import("extract.zig");
const github = @import("github.zig");
const http_fetch = @import("http_fetch.zig");

pub const extract_archive = extract.extractArchive;
pub const detectArchiveKind = extract.detectKind;
pub const ArchiveKind = extract.ArchiveKind;
pub const github_fetch = github.fetchReleases;
pub const github_releases_deinit = github.releasesDeinit;
pub const github_pick = github.pickBestUpgrade;

pub const GithubUpdateOptions = struct {
    owner: []const u8,
    repo: []const u8,
    current_version: []const u8,
    /// Substring that must appear in the release asset file name.
    asset_name_substring: []const u8,
    /// Path to the executable inside the extracted tree (use `/` separators).
    bin_path_in_archive: []const u8,
    /// Absolute path to a directory used for downloads and extraction (caller creates it).
    work_dir_abs: []const u8,
    strip_components: u32 = 0,
    api_base: []const u8 = "https://api.github.com",
    auth_token: ?[]const u8 = null,
    include_prerelease: bool = false,
    archive_kind: ?ArchiveKind = null,
};

pub const UpdateStatus = union(enum) {
    up_to_date: struct { version: []const u8 },
    updated: struct { tag: []const u8 },
};

/// Fetch releases, pick a compatible upgrade, download, extract `bin_path_in_archive`, then `replace.selfReplace`.
/// Caller must call `replace.init` at startup on Windows. Free string fields with `updateStatusDeinit`.
pub fn updateFromGithub(
    allocator: std.mem.Allocator,
    client: *std.http.Client,
    opts: GithubUpdateOptions,
) !UpdateStatus {
    const releases = try github.fetchReleases(
        allocator,
        client,
        opts.owner,
        opts.repo,
        opts.api_base,
        opts.auth_token,
    );
    defer github.releasesDeinit(allocator, releases);

    const pick = github.pickBestUpgrade(
        releases,
        opts.current_version,
        opts.asset_name_substring,
        opts.include_prerelease,
    ) orelse {
        return .{ .up_to_date = .{ .version = try allocator.dupe(u8, opts.current_version) } };
    };

    const rel = releases[pick.release_index];
    const asset = rel.assets[pick.asset_index];

    var wdir = try std.fs.openDirAbsolute(opts.work_dir_abs, .{});
    defer wdir.close();

    const dl_path = try std.fs.path.join(allocator, &.{ opts.work_dir_abs, "self_update_download" });
    defer allocator.free(dl_path);

    var auth_val: ?[]u8 = null;
    defer if (auth_val) |v| allocator.free(v);

    var dh: [3]std.http.Header = undefined;
    var dh_len: usize = 0;
    dh[dh_len] = .{ .name = "Accept", .value = "application/octet-stream" };
    dh_len += 1;
    if (opts.auth_token) |t| {
        auth_val = try std.fmt.allocPrint(allocator, "token {s}", .{t});
        dh[dh_len] = .{ .name = "Authorization", .value = auth_val.? };
        dh_len += 1;
    }

    try http_fetch.downloadUrlToFileAbsolute(client, asset.download_url, dh[0..dh_len], dl_path);

    const kind = opts.archive_kind orelse extract.detectKind(asset.name);
    try extract.extractArchive(dl_path, wdir, kind, opts.strip_components, "");

    const out_exe = try std.fs.path.join(allocator, &.{ opts.work_dir_abs, "self_update_next_exe" });
    defer allocator.free(out_exe);

    try extract.copyExtractedFile(wdir, opts.bin_path_in_archive, out_exe);

    try replace.selfReplace(allocator, out_exe);

    return .{ .updated = .{ .tag = try allocator.dupe(u8, rel.tag_name) } };
}

pub fn updateStatusDeinit(allocator: std.mem.Allocator, s: UpdateStatus) void {
    switch (s) {
        .up_to_date => |x| allocator.free(x.version),
        .updated => |x| allocator.free(x.tag),
    }
}

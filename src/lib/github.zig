const std = @import("std");
const http_fetch = @import("http_fetch.zig");
const version_compat = @import("version_compat.zig");

pub const Asset = struct {
    name: []const u8,
    download_url: []const u8,
};

pub const Release = struct {
    tag_name: []const u8,
    name: ?[]const u8,
    draft: bool,
    prerelease: bool,
    assets: []const Asset,
};

const ApiAsset = struct {
    name: []const u8,
    browser_download_url: []const u8,
};

const ApiRelease = struct {
    tag_name: []const u8,
    name: ?[]const u8 = null,
    draft: bool = false,
    prerelease: bool = false,
    assets: []const ApiAsset,
};

pub const Error = http_fetch.FetchError || std.json.ParseFromSliceError || std.mem.Allocator.Error;

fn cloneRelease(allocator: std.mem.Allocator, ar: ApiRelease) Error!Release {
    const assets = try allocator.alloc(Asset, ar.assets.len); // returned as []const Asset
    errdefer allocator.free(assets);
    for (ar.assets, 0..) |a, i| {
        assets[i] = .{
            .name = try allocator.dupe(u8, a.name),
            .download_url = try allocator.dupe(u8, a.browser_download_url),
        };
    }
    errdefer for (assets) |x| {
        allocator.free(x.name);
        allocator.free(x.download_url);
    };

    const tag = try allocator.dupe(u8, ar.tag_name);
    errdefer allocator.free(tag);

    const nm: ?[]const u8 = if (ar.name) |n| try allocator.dupe(u8, n) else null;
    errdefer if (nm) |s| allocator.free(s);

    return .{
        .tag_name = tag,
        .name = nm,
        .draft = ar.draft,
        .prerelease = ar.prerelease,
        .assets = assets,
    };
}

pub fn releaseDeinit(allocator: std.mem.Allocator, r: Release) void {
    allocator.free(r.tag_name);
    if (r.name) |n| allocator.free(n);
    for (r.assets) |a| {
        allocator.free(a.name);
        allocator.free(a.download_url);
    }
    allocator.free(r.assets);
}

pub fn releasesDeinit(allocator: std.mem.Allocator, releases: []Release) void {
    for (releases) |r| releaseDeinit(allocator, r);
    allocator.free(releases);
}

pub fn fetchReleases(
    allocator: std.mem.Allocator,
    client: *std.http.Client,
    owner: []const u8,
    repo: []const u8,
    api_base: []const u8,
    auth_token: ?[]const u8,
) Error![]Release {
    var auth_buf: ?[]u8 = null;
    defer if (auth_buf) |b| allocator.free(b);

    var header_items: [4]std.http.Header = undefined;
    var n: usize = 0;
    header_items[n] = .{ .name = "Accept", .value = "application/vnd.github+json" };
    n += 1;
    header_items[n] = .{ .name = "X-GitHub-Api-Version", .value = "2022-11-28" };
    n += 1;
    if (auth_token) |t| {
        auth_buf = try std.fmt.allocPrint(allocator, "token {s}", .{t});
        header_items[n] = .{ .name = "Authorization", .value = auth_buf.? };
        n += 1;
    }
    const headers = header_items[0..n];

    var list: std.ArrayList(Release) = .empty;
    errdefer {
        for (list.items) |r| releaseDeinit(allocator, r);
        list.deinit(allocator);
    }

    var page: u32 = 1;
    while (true) {
        const url = try std.fmt.allocPrint(
            allocator,
            "{s}/repos/{s}/{s}/releases?per_page=100&page={d}",
            .{ api_base, owner, repo, page },
        );
        defer allocator.free(url);

        const body = try http_fetch.fetchUrl(allocator, client, url, headers);
        defer allocator.free(body);

        const parsed = try std.json.parseFromSlice([]const ApiRelease, allocator, body, .{
            .ignore_unknown_fields = true,
        });
        defer parsed.deinit();

        if (parsed.value.len == 0) break;

        for (parsed.value) |ar| {
            try list.append(try cloneRelease(allocator, ar));
        }

        page += 1;
    }

    return try list.toOwnedSlice(allocator);
}

/// Indices into a `releases` slice for the best upgrade and matching asset name.
pub const Pick = struct {
    release_index: usize,
    asset_index: usize,
};

pub fn pickBestUpgrade(
    releases: []const Release,
    current_version: []const u8,
    target_substring: []const u8,
    include_prerelease: bool,
) ?Pick {
    var best: ?Pick = null;
    var best_ver: ?std.SemanticVersion = null;

    for (releases, 0..) |r, ri| {
        if (r.draft) continue;
        if (r.prerelease and !include_prerelease) continue;
        const ok_compat = version_compat.bumpIsCompatible(current_version, r.tag_name) catch continue;
        if (!ok_compat) continue;
        const ok_gt = version_compat.bumpIsGreater(current_version, r.tag_name) catch continue;
        if (!ok_gt) continue;

        var ai_found: ?usize = null;
        for (r.assets, 0..) |a, ai| {
            if (std.mem.indexOf(u8, a.name, target_substring) != null) {
                ai_found = ai;
                break;
            }
        }
        const ai = ai_found orelse continue;

        const ver = version_compat.parseVersionTag(r.tag_name) catch continue;
        if (best_ver) |bv| {
            if (ver.order(bv) != .gt) continue;
        }
        best_ver = ver;
        best = .{ .release_index = ri, .asset_index = ai };
    }
    return best;
}

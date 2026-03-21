//! Semver helpers aligned with the `self_update` Rust crate's compatibility rules.
const std = @import("std");

pub fn parseVersionTag(tag: []const u8) !std.SemanticVersion {
    const t = if (tag.len > 0 and (tag[0] == 'v' or tag[0] == 'V')) tag[1..] else tag;
    return std.SemanticVersion.parse(t);
}

pub fn bumpIsGreater(current: []const u8, other: []const u8) !bool {
    const cur = try parseVersionTag(current);
    const oth = try parseVersionTag(other);
    return oth.order(cur) == .gt;
}

/// Whether `other` is an allowed upgrade from `current` (same rules as Rust `bump_is_compatible`).
pub fn bumpIsCompatible(current: []const u8, other: []const u8) !bool {
    const cur = try parseVersionTag(current);
    const oth = try parseVersionTag(other);

    // Mirrors Rust `bump_is_compatible` (including its pre-release branch rules).
    if (cur.pre != null) {
        return cur.major == oth.major and
            ((oth.minor >= cur.minor) or
            (cur.minor == oth.minor and oth.patch >= cur.patch));
    }
    if (oth.major == 0 and cur.major == 0) {
        return cur.minor == oth.minor and oth.patch > cur.patch and oth.pre == null;
    }
    if (oth.major > 0) {
        return cur.major == oth.major and
            ((oth.minor > cur.minor) or
            (oth.minor == cur.minor and oth.patch > cur.patch)) and oth.pre == null;
    }
    return false;
}

pub fn bumpIsMajor(current: []const u8, other: []const u8) !bool {
    const cur = try parseVersionTag(current);
    const oth = try parseVersionTag(other);
    return oth.major > cur.major;
}

pub fn bumpIsMinor(current: []const u8, other: []const u8) !bool {
    const cur = try parseVersionTag(current);
    const oth = try parseVersionTag(other);
    return cur.major == oth.major and oth.minor > cur.minor;
}

pub fn bumpIsPatch(current: []const u8, other: []const u8) !bool {
    const cur = try parseVersionTag(current);
    const oth = try parseVersionTag(other);
    return cur.major == oth.major and cur.minor == oth.minor and oth.patch > cur.patch;
}

test "bump greater" {
    try std.testing.expect(try bumpIsGreater("1.2.0", "1.2.3"));
    try std.testing.expect(try bumpIsGreater("0.2.0", "1.2.3"));
    try std.testing.expect(try bumpIsGreater("0.2.0", "0.2.3"));
}

test "bump compatible (rust cases)" {
    try std.testing.expect(!try bumpIsCompatible("1.2.0", "2.3.1"));
    try std.testing.expect(!try bumpIsCompatible("0.2.0", "2.3.1"));
    try std.testing.expect(!try bumpIsCompatible("1.2.3", "3.3.0"));
    try std.testing.expect(!try bumpIsCompatible("1.2.3", "0.2.0"));
    try std.testing.expect(!try bumpIsCompatible("0.2.0", "0.3.0"));
    try std.testing.expect(!try bumpIsCompatible("0.3.0", "0.2.0"));
    try std.testing.expect(!try bumpIsCompatible("1.2.3", "1.1.0"));
    try std.testing.expect(!try bumpIsCompatible("2.0.0", "2.0.0-alpha.1"));
    try std.testing.expect(!try bumpIsCompatible("1.2.3", "2.0.0-alpha.1"));
    try std.testing.expect(!try bumpIsCompatible("2.0.0-alpha.1", "3.0.0"));

    try std.testing.expect(try bumpIsCompatible("1.2.0", "1.2.3"));
    try std.testing.expect(try bumpIsCompatible("0.2.0", "0.2.3"));
    try std.testing.expect(try bumpIsCompatible("1.2.0", "1.3.3"));
    try std.testing.expect(try bumpIsCompatible("2.0.0-alpha.0", "2.0.0-alpha.1"));
    try std.testing.expect(try bumpIsCompatible("2.0.0-alpha.0", "2.0.0"));
    try std.testing.expect(try bumpIsCompatible("2.0.0-alpha.0", "2.0.1"));
    try std.testing.expect(try bumpIsCompatible("2.0.0-alpha.0", "2.1.0"));
}

//! Self-update: GitHub releases, archives, and in-place executable replacement / uninstall.
pub const replace = @import("replace.zig");
pub const uninstall = @import("uninstall.zig");
pub const update = @import("update.zig");
pub const version_compat = @import("version_compat.zig");
pub const github = @import("github.zig");
pub const extract = @import("extract.zig");

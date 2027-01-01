//! The files of a project at one moment.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const File = struct {
    path: []const u8,
    hash: u64,
};

/// Owns a copy of every path.
pub const Snapshot = struct {
    files: std.ArrayList(File),

    pub const empty: Snapshot = .{ .files = .empty };

    pub fn deinit(self: *Snapshot, gpa: Allocator) void {
        for (self.files.items) |file| gpa.free(file.path);
        self.files.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a file. Every path is added once.
    pub fn add(self: *Snapshot, gpa: Allocator, path: []const u8, hash: u64) Allocator.Error!void {
        try self.files.ensureUnusedCapacity(gpa, 1);
        self.files.appendAssumeCapacity(.{ .path = try gpa.dupe(u8, path), .hash = hash });
    }

    pub fn hashOf(self: *const Snapshot, path: []const u8) ?u64 {
        for (self.files.items) |file| {
            if (mem.eql(u8, file.path, path)) return file.hash;
        }
        return null;
    }

    pub fn changedSince(self: *const Snapshot, gpa: Allocator, old: *const Snapshot) Allocator.Error![]const []const u8 {
        var before: std.StringHashMapUnmanaged(u64) = .empty;
        defer before.deinit(gpa);
        try before.ensureTotalCapacity(gpa, @intCast(old.files.items.len));
        for (old.files.items) |file| before.putAssumeCapacity(file.path, file.hash);
        var out: std.ArrayList([]const u8) = .empty;
        errdefer out.deinit(gpa);
        for (self.files.items) |file| {
            if (before.get(file.path) != file.hash) try out.append(gpa, file.path);
        }
        return out.toOwnedSlice(gpa);
    }
};

//! The files of a project at one moment.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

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
};

test "remembers hashes" {
    var snapshot: Snapshot = .empty;
    defer snapshot.deinit(testing.allocator);
    try snapshot.add(testing.allocator, "a.zig", 1);
    try testing.expectEqual(1, snapshot.hashOf("a.zig"));
    try testing.expectEqual(null, snapshot.hashOf("b.zig"));
}

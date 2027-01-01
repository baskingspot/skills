//! How a translator renders the terms of one project.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Entry = struct {
    term: []const u8,
    translation: []const u8,
};

/// Owns a copy of every string.
pub const Glossary = struct {
    entries: std.ArrayList(Entry),

    pub const empty: Glossary = .{ .entries = .empty };

    pub fn deinit(self: *Glossary, gpa: Allocator) void {
        for (self.entries.items) |entry| {
            gpa.free(entry.term);
            gpa.free(entry.translation);
        }
        self.entries.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a term. Every term is added once.
    pub fn add(self: *Glossary, gpa: Allocator, term: []const u8, translation: []const u8) Allocator.Error!void {
        try self.entries.ensureUnusedCapacity(gpa, 1);
        const own_term = try gpa.dupe(u8, term);
        errdefer gpa.free(own_term);
        self.entries.appendAssumeCapacity(.{ .term = own_term, .translation = try gpa.dupe(u8, translation) });
    }

    pub fn translate(self: *const Glossary, term: []const u8) ?[]const u8 {
        for (self.entries.items) |entry| {
            if (mem.eql(u8, entry.term, term)) return entry.translation;
        }
        return null;
    }
};

test "translates terms" {
    var glossary: Glossary = .empty;
    defer glossary.deinit(testing.allocator);
    try glossary.add(testing.allocator, "hull", "skrov");
    try testing.expectEqualStrings("skrov", glossary.translate("hull").?);
    try testing.expectEqual(null, glossary.translate("mast"));
}

//! The text of one open file, as lines.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

/// Owns every line.
pub const Document = struct {
    lines: std.ArrayList([]u8),

    pub const empty: Document = .{ .lines = .empty };

    pub fn deinit(self: *Document, gpa: Allocator) void {
        for (self.lines.items) |text| gpa.free(text);
        self.lines.deinit(gpa);
        self.* = undefined;
    }

    pub fn len(self: *const Document) usize {
        return self.lines.items.len;
    }

    pub fn line(self: *const Document, index: usize) []const u8 {
        return self.lines.items[index];
    }

    /// Inserts a line before `index`, which may be `len()`.
    pub fn insert(self: *Document, gpa: Allocator, index: usize, text: []const u8) Allocator.Error!void {
        try self.lines.ensureUnusedCapacity(gpa, 1);
        self.lines.insertAssumeCapacity(index, try gpa.dupe(u8, text));
    }

    pub fn replace(self: *Document, gpa: Allocator, index: usize, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        gpa.free(self.lines.items[index]);
        self.lines.items[index] = copy;
    }

    pub fn delete(self: *Document, gpa: Allocator, index: usize) Allocator.Error!void {
        gpa.free(self.lines.orderedRemove(index));
    }
};

test "edits lines" {
    var document: Document = .empty;
    defer document.deinit(testing.allocator);
    try document.insert(testing.allocator, 0, "one");
    try document.insert(testing.allocator, 1, "three");
    try document.insert(testing.allocator, 1, "two");
    try document.replace(testing.allocator, 0, "ONE");
    try document.delete(testing.allocator, 2);
    try testing.expectEqual(2, document.len());
    try testing.expectEqualStrings("ONE", document.line(0));
    try testing.expectEqualStrings("two", document.line(1));
}

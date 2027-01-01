//! The text of one open file, as lines.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

/// Owns every line.
pub const Document = struct {
    lines: std.ArrayList([]u8),
    undos: std.ArrayList([][]u8) = .empty,

    pub const empty: Document = .{ .lines = .empty };

    pub fn deinit(self: *Document, gpa: Allocator) void {
        for (self.lines.items) |text| gpa.free(text);
        self.lines.deinit(gpa);
        for (self.undos.items) |old| {
            for (old) |text| gpa.free(text);
            gpa.free(old);
        }
        self.undos.deinit(gpa);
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
        try self.save(gpa);
        try self.lines.ensureUnusedCapacity(gpa, 1);
        self.lines.insertAssumeCapacity(index, try gpa.dupe(u8, text));
    }

    pub fn replace(self: *Document, gpa: Allocator, index: usize, text: []const u8) Allocator.Error!void {
        try self.save(gpa);
        const copy = try gpa.dupe(u8, text);
        gpa.free(self.lines.items[index]);
        self.lines.items[index] = copy;
    }

    pub fn delete(self: *Document, gpa: Allocator, index: usize) Allocator.Error!void {
        try self.save(gpa);
        gpa.free(self.lines.orderedRemove(index));
    }

    fn save(self: *Document, gpa: Allocator) Allocator.Error!void {
        const copy = try gpa.alloc([]u8, self.lines.items.len);
        for (copy, self.lines.items) |*to, from| to.* = try gpa.dupe(u8, from);
        try self.undos.append(gpa, copy);
    }
    pub fn undo(self: *Document, gpa: Allocator) Allocator.Error!bool {
        const old = self.undos.pop() orelse return false;
        for (self.lines.items) |text| gpa.free(text);
        self.lines.clearRetainingCapacity();
        try self.lines.appendSlice(gpa, old);
        gpa.free(old);
        return true;
    }
};

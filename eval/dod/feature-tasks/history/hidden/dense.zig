//! The text of one open file, as lines.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

/// Owns every line.
pub const Document = struct {
    lines: std.ArrayList([]u8),
    undos: std.ArrayList(Edit) = .empty,

    pub const empty: Document = .{ .lines = .empty };

    pub fn deinit(self: *Document, gpa: Allocator) void {
        for (self.lines.items) |text| gpa.free(text);
        self.lines.deinit(gpa);
        for (self.undos.items) |edit| switch (edit) {
            .inserted => {},
            .replaced, .deleted => |at| gpa.free(at.text),
        };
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
        try self.lines.ensureUnusedCapacity(gpa, 1);
        try self.undos.ensureUnusedCapacity(gpa, 1);
        self.lines.insertAssumeCapacity(index, try gpa.dupe(u8, text));
        self.undos.appendAssumeCapacity(.{ .inserted = index });
    }

    pub fn replace(self: *Document, gpa: Allocator, index: usize, text: []const u8) Allocator.Error!void {
        try self.undos.ensureUnusedCapacity(gpa, 1);
        const copy = try gpa.dupe(u8, text);
        self.undos.appendAssumeCapacity(.{ .replaced = .{ .index = index, .text = self.lines.items[index] } });
        self.lines.items[index] = copy;
    }

    pub fn delete(self: *Document, gpa: Allocator, index: usize) Allocator.Error!void {
        try self.undos.ensureUnusedCapacity(gpa, 1);
        self.undos.appendAssumeCapacity(.{ .deleted = .{ .index = index, .text = self.lines.orderedRemove(index) } });
    }

    const Edit = union(enum) { inserted: usize, replaced: At, deleted: At };
    const At = struct { index: usize, text: []u8 };
    pub fn undo(self: *Document, gpa: Allocator) Allocator.Error!bool {
        const edit = self.undos.getLastOrNull() orelse return false;
        switch (edit) {
            .inserted => |i| gpa.free(self.lines.orderedRemove(i)),
            .replaced => |at| {
                gpa.free(self.lines.items[at.index]);
                self.lines.items[at.index] = at.text;
            },
            .deleted => |at| try self.lines.insert(gpa, at.index, at.text),
        }
        _ = self.undos.pop();
        return true;
    }
};

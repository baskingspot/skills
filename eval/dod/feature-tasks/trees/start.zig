//! The trees a city looks after.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Tree = struct {
    species: u16,
    planted: u16,
    height_cm: u32,
};

pub const Trees = struct {
    list: std.ArrayList(Tree),

    pub const empty: Trees = .{ .list = .empty };

    pub fn deinit(self: *Trees, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Trees, gpa: Allocator, species: u16, planted: u16, height_cm: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .species = species, .planted = planted, .height_cm = height_cm });
        return @intCast(self.list.items.len - 1);
    }

    /// How many trees are taller than `cm`. The storm warning page polls it.
    pub fn countTaller(self: *const Trees, cm: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*row| {
            if (row.height_cm > cm) n += 1;
        }
        return n;
    }
};

test "counts tall trees" {
    var trees: Trees = .empty;
    defer trees.deinit(testing.allocator);
    _ = try trees.add(testing.allocator, 4, 1980, 1200);
    _ = try trees.add(testing.allocator, 4, 2015, 300);
    try testing.expectEqual(1, trees.countTaller(1000));
}

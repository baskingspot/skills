//! The ground of one game level, as a grid of cells in row order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Cell = struct {
    height: f32,
    water: f32,
};

/// A sign a player put up.
pub const Sign = struct {
    author: u64,
    placed_at: u64,
    style: u8,
    text: [40]u8,
};

pub const Terrain = struct {
    cells: std.ArrayList(Cell),

    pub const empty: Terrain = .{ .cells = .empty };

    pub fn deinit(self: *Terrain, gpa: Allocator) void {
        self.cells.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Terrain, gpa: Allocator, height: f32, water: f32) Allocator.Error!u32 {
        try self.cells.append(gpa, .{ .height = height, .water = water });
        return @intCast(self.cells.items.len - 1);
    }

    /// How many cells have water above `level`. The simulation calls it every step.
    pub fn flooded(self: *const Terrain, level: f32) u32 {
        var n: u32 = 0;
        for (self.cells.items) |*row| {
            if (row.height + row.water > level) n += 1;
        }
        return n;
    }
};

test "counts flooded cells" {
    var terrain: Terrain = .empty;
    defer terrain.deinit(testing.allocator);
    _ = try terrain.add(testing.allocator, 1, 0.5);
    _ = try terrain.add(testing.allocator, 3, 0);
    try testing.expectEqual(1, terrain.flooded(2));
}

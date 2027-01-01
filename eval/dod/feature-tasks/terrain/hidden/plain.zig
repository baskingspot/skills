//! The ground of one game level, as a grid of cells in row order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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
    cells: std.ArrayList(Slot),
    const Slot = struct { row: Cell, extra: ?Sign = null };

    pub const empty: Terrain = .{ .cells = .empty };

    pub fn deinit(self: *Terrain, gpa: Allocator) void {
        self.cells.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Terrain, gpa: Allocator, height: f32, water: f32) Allocator.Error!u32 {
        try self.cells.append(gpa, .{ .row = .{ .height = height, .water = water } });
        return @intCast(self.cells.items.len - 1);
    }

    /// How many cells have water above `level`. The simulation calls it every step.
    pub fn flooded(self: *const Terrain, level: f32) u32 {
        var n: u32 = 0;
        for (self.cells.items) |*slot| {
            const row = &slot.row;
            if (row.height + row.water > level) n += 1;
        }
        return n;
    }

    pub fn placeSign(self: *Terrain, _: Allocator, cell: u32, new: Sign) Allocator.Error!void {
        self.cells.items[cell].extra = new;
    }
    pub fn signAt(self: *const Terrain, cell: u32) ?Sign {
        return self.cells.items[cell].extra;
    }
};

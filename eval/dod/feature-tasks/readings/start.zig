//! What one sensor measured, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Reading = struct {
    at: u32,
    value: f32,
};

pub const Readings = struct {
    rows: std.ArrayList(Reading),

    pub const empty: Readings = .{ .rows = .empty };

    pub fn deinit(self: *Readings, gpa: Allocator) void {
        self.rows.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Readings, gpa: Allocator, at: u32, value: f32) Allocator.Error!u32 {
        try self.rows.append(gpa, .{ .at = at, .value = value });
        return @intCast(self.rows.items.len - 1);
    }

    /// How many readings are over `limit`. The dashboard refreshes it constantly.
    pub fn countOver(self: *const Readings, limit: f32) u32 {
        var n: u32 = 0;
        for (self.rows.items) |*row| {
            if (row.value > limit) n += 1;
        }
        return n;
    }
};

test "counts high readings" {
    var readings: Readings = .empty;
    defer readings.deinit(testing.allocator);
    _ = try readings.add(testing.allocator, 10, 1.5);
    _ = try readings.add(testing.allocator, 20, 7);
    try testing.expectEqual(1, readings.countOver(2));
}

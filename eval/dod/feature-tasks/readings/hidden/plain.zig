//! What one sensor measured, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Reading = struct {
    at: u32,
    value: f32,
};

pub const Readings = struct {
    rows: std.ArrayList(Slot),
    const Slot = struct { row: Reading, extra: ?[]u8 = null };

    pub const empty: Readings = .{ .rows = .empty };

    pub fn deinit(self: *Readings, gpa: Allocator) void {
        for (self.rows.items) |slot| if (slot.extra) |text| gpa.free(text);
        self.rows.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Readings, gpa: Allocator, at: u32, value: f32) Allocator.Error!u32 {
        try self.rows.append(gpa, .{ .row = .{ .at = at, .value = value } });
        return @intCast(self.rows.items.len - 1);
    }

    /// How many readings are over `limit`. The dashboard refreshes it constantly.
    pub fn countOver(self: *const Readings, limit: f32) u32 {
        var n: u32 = 0;
        for (self.rows.items) |*slot| {
            const row = &slot.row;
            if (row.value > limit) n += 1;
        }
        return n;
    }

    pub fn annotate(self: *Readings, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        const slot = &self.rows.items[index];
        if (slot.extra) |old| gpa.free(old);
        slot.extra = copy;
    }
    pub fn note(self: *const Readings, index: u32) ?[]const u8 {
        return self.rows.items[index].extra;
    }
};

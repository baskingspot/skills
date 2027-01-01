//! What one sensor measured, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Reading = struct {
    at: u32,
    value: f32,
};

pub const Readings = struct {
    rows: std.ArrayList(Reading),
    notes: std.array_hash_map.Auto(u32, []u8) = .empty,

    pub const empty: Readings = .{ .rows = .empty };

    pub fn deinit(self: *Readings, gpa: Allocator) void {
        for (self.notes.values()) |text| gpa.free(text);
        self.rows.deinit(gpa);
        self.notes.deinit(gpa);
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

    pub fn annotate(self: *Readings, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        errdefer gpa.free(copy);
        const entry = try self.notes.getOrPut(gpa, index);
        if (entry.found_existing) gpa.free(entry.value_ptr.*);
        entry.value_ptr.* = copy;
    }
    pub fn note(self: *const Readings, index: u32) ?[]const u8 {
        return self.notes.get(index);
    }
};

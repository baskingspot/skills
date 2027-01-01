//! The trees a city looks after.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Tree = struct {
    species: u16,
    planted: u16,
    height_cm: u32,
};

pub const Trees = struct {
    list: std.ArrayList(Tree),
    notes: std.array_hash_map.Auto(u32, []u8) = .empty,

    pub const empty: Trees = .{ .list = .empty };

    pub fn deinit(self: *Trees, gpa: Allocator) void {
        for (self.notes.values()) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.notes.deinit(gpa);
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

    pub fn reportDamage(self: *Trees, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        errdefer gpa.free(copy);
        const entry = try self.notes.getOrPut(gpa, index);
        if (entry.found_existing) gpa.free(entry.value_ptr.*);
        entry.value_ptr.* = copy;
    }
    pub fn damage(self: *const Trees, index: u32) ?[]const u8 {
        return self.notes.get(index);
    }
};

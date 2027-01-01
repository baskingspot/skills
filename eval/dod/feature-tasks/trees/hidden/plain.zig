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
    list: std.ArrayList(Slot),
    const Slot = struct { row: Tree, extra: ?[]u8 = null };

    pub const empty: Trees = .{ .list = .empty };

    pub fn deinit(self: *Trees, gpa: Allocator) void {
        for (self.list.items) |slot| if (slot.extra) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Trees, gpa: Allocator, species: u16, planted: u16, height_cm: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .row = .{ .species = species, .planted = planted, .height_cm = height_cm } });
        return @intCast(self.list.items.len - 1);
    }

    /// How many trees are taller than `cm`. The storm warning page polls it.
    pub fn countTaller(self: *const Trees, cm: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*slot| {
            const row = &slot.row;
            if (row.height_cm > cm) n += 1;
        }
        return n;
    }

    pub fn reportDamage(self: *Trees, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        const slot = &self.list.items[index];
        if (slot.extra) |old| gpa.free(old);
        slot.extra = copy;
    }
    pub fn damage(self: *const Trees, index: u32) ?[]const u8 {
        return self.list.items[index].extra;
    }
};

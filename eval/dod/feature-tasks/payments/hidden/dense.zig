//! The card payments a shop took, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Payment = struct {
    cents: u32,
    taken_at: u32,
};

pub const Payments = struct {
    list: std.ArrayList(Payment),
    notes: std.array_hash_map.Auto(u32, []u8) = .empty,

    pub const empty: Payments = .{ .list = .empty };

    pub fn deinit(self: *Payments, gpa: Allocator) void {
        for (self.notes.values()) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.notes.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Payments, gpa: Allocator, cents: u32, taken_at: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .cents = cents, .taken_at = taken_at });
        return @intCast(self.list.items.len - 1);
    }

    /// How many payments are at least `cents`. The fraud check runs it after
    /// every sale.
    pub fn countFrom(self: *const Payments, cents: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*row| {
            if (row.cents >= cents) n += 1;
        }
        return n;
    }

    pub fn dispute(self: *Payments, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        errdefer gpa.free(copy);
        const entry = try self.notes.getOrPut(gpa, index);
        if (entry.found_existing) gpa.free(entry.value_ptr.*);
        entry.value_ptr.* = copy;
    }
    pub fn disputeOf(self: *const Payments, index: u32) ?[]const u8 {
        return self.notes.get(index);
    }
};

//! The card payments a shop took, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Payment = struct {
    cents: u32,
    taken_at: u32,
};

pub const Payments = struct {
    list: std.ArrayList(Slot),
    const Slot = struct { row: Payment, extra: ?[]u8 = null };

    pub const empty: Payments = .{ .list = .empty };

    pub fn deinit(self: *Payments, gpa: Allocator) void {
        for (self.list.items) |slot| if (slot.extra) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Payments, gpa: Allocator, cents: u32, taken_at: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .row = .{ .cents = cents, .taken_at = taken_at } });
        return @intCast(self.list.items.len - 1);
    }

    /// How many payments are at least `cents`. The fraud check runs it after
    /// every sale.
    pub fn countFrom(self: *const Payments, cents: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*slot| {
            const row = &slot.row;
            if (row.cents >= cents) n += 1;
        }
        return n;
    }

    pub fn dispute(self: *Payments, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        const slot = &self.list.items[index];
        if (slot.extra) |old| gpa.free(old);
        slot.extra = copy;
    }
    pub fn disputeOf(self: *const Payments, index: u32) ?[]const u8 {
        return self.list.items[index].extra;
    }
};

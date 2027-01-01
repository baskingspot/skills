//! The card payments a shop took, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Payment = struct {
    cents: u32,
    taken_at: u32,
};

pub const Payments = struct {
    list: std.ArrayList(Payment),

    pub const empty: Payments = .{ .list = .empty };

    pub fn deinit(self: *Payments, gpa: Allocator) void {
        self.list.deinit(gpa);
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
};

test "counts large payments" {
    var payments: Payments = .empty;
    defer payments.deinit(testing.allocator);
    _ = try payments.add(testing.allocator, 1999, 10);
    _ = try payments.add(testing.allocator, 250, 20);
    try testing.expectEqual(1, payments.countFrom(1000));
}

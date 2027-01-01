//! The open orders of a bakery.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Order = struct {
    customer: u32,
    cents: u32,
};

pub const Orders = struct {
    list: std.ArrayList(Order),

    pub const empty: Orders = .{ .list = .empty };

    pub fn deinit(self: *Orders, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the order's index, which counts up from 0.
    pub fn add(self: *Orders, gpa: Allocator, order: Order) Allocator.Error!u32 {
        try self.list.append(gpa, order);
        return @intCast(self.list.items.len - 1);
    }

    pub fn get(self: *const Orders, index: u32) Order {
        return self.list.items[index];
    }

    pub fn totalCents(self: *const Orders) u64 {
        var total: u64 = 0;
        for (self.list.items) |order| total += order.cents;
        return total;
    }
};

test "adds up the orders" {
    var orders: Orders = .empty;
    defer orders.deinit(testing.allocator);
    _ = try orders.add(testing.allocator, .{ .customer = 1, .cents = 450 });
    _ = try orders.add(testing.allocator, .{ .customer = 2, .cents = 300 });
    try testing.expectEqual(750, orders.totalCents());
}

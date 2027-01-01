//! The open orders of a bakery.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Order = struct {
    customer: u32,
    cents: u32,
    /// Seconds since the epoch.
    deliver_at: u64,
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

    pub fn latestDelivery(self: *const Orders) ?u64 {
        var latest: ?u64 = null;
        for (self.list.items) |order| latest = @max(latest orelse 0, order.deliver_at);
        return latest;
    }
};

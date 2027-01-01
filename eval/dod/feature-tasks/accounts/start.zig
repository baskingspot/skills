//! The accounts of one bank branch.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Account = struct {
    owner: u32,
    balance_cents: i64,
};

/// A court order that blocks an account.
pub const Hold = struct {
    case_number: [24]u8,
    officer: u32,
    from: u64,
    until: ?u64,
};

pub const Accounts = struct {
    list: std.ArrayList(Account),

    pub const empty: Accounts = .{ .list = .empty };

    pub fn deinit(self: *Accounts, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Accounts, gpa: Allocator, owner: u32, balance_cents: i64) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .owner = owner, .balance_cents = balance_cents });
        return @intCast(self.list.items.len - 1);
    }

    /// How many accounts are below `limit`. The risk monitor polls it.
    pub fn countBelow(self: *const Accounts, limit: i64) u32 {
        var n: u32 = 0;
        for (self.list.items) |*row| {
            if (row.balance_cents < limit) n += 1;
        }
        return n;
    }
};

test "counts low balances" {
    var accounts: Accounts = .empty;
    defer accounts.deinit(testing.allocator);
    _ = try accounts.add(testing.allocator, 1, 500);
    _ = try accounts.add(testing.allocator, 2, -20);
    try testing.expectEqual(1, accounts.countBelow(0));
}

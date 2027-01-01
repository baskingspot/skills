//! The accounts of one bank branch.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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
    holds: std.array_hash_map.Auto(u32, Hold) = .empty,

    pub const empty: Accounts = .{ .list = .empty };

    pub fn deinit(self: *Accounts, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.holds.deinit(gpa);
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

    pub fn setHold(self: *Accounts, gpa: Allocator, account: u32, new: ?Hold) Allocator.Error!void {
        if (new) |h| try self.holds.put(gpa, account, h) else _ = self.holds.swapRemove(account);
    }
    pub fn holdOn(self: *const Accounts, account: u32) ?Hold {
        return self.holds.get(account);
    }
};

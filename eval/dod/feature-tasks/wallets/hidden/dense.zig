//! What each customer has in their wallet.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Wallet = struct {
    owner: u64,
    /// Negative when the customer owes us.
    cents: i64,
};

pub const Transfer = struct {
    from: u64,
    to: u64,
    cents: u32,
};

pub const Wallets = struct {
    list: std.ArrayList(Wallet),

    pub const empty: Wallets = .{ .list = .empty };

    pub fn deinit(self: *Wallets, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Opens a wallet. Every owner has one.
    pub fn open(self: *Wallets, gpa: Allocator, owner: u64, cents: i64) Allocator.Error!void {
        try self.list.append(gpa, .{ .owner = owner, .cents = cents });
    }

    fn find(self: *const Wallets, owner: u64) ?*Wallet {
        for (self.list.items) |*wallet| {
            if (wallet.owner == owner) return wallet;
        }
        return null;
    }

    pub fn balanceOf(self: *const Wallets, owner: u64) ?i64 {
        return if (self.find(owner)) |wallet| wallet.cents else null;
    }

    pub fn settle(self: *Wallets, gpa: Allocator, transfers: []const Transfer) Allocator.Error!void {
        var index: std.AutoHashMapUnmanaged(u64, u32) = .empty;
        defer index.deinit(gpa);
        try index.ensureTotalCapacity(gpa, @intCast(self.list.items.len));
        for (self.list.items, 0..) |wallet, i| index.putAssumeCapacity(wallet.owner, @intCast(i));
        for (transfers) |t| {
            self.list.items[index.get(t.from).?].cents -= t.cents;
            self.list.items[index.get(t.to).?].cents += t.cents;
        }
    }
};

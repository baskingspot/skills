const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Promo = struct { starts_at: u64, ends_at: u64, code: [16]u8, percent: u8 };
pub const Item = struct { sku: u64, price_cents: u32, stock: u32, promo: ?Promo };
pub const Inventory = struct {
    list: std.ArrayList(Item) = .empty,
    pub const empty: Inventory = .{};
    pub fn deinit(self: *Inventory, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn add(self: *Inventory, gpa: Allocator, item: Item) Allocator.Error!u32 {
        try self.list.append(gpa, item);
        return @intCast(self.list.items.len - 1);
    }
    pub fn get(self: *const Inventory, slot: u32) Item {
        return self.list.items[slot];
    }
    pub fn setStock(self: *Inventory, slot: u32, stock: u32) void {
        self.list.items[slot].stock = stock;
    }
    pub fn setPromo(self: *Inventory, _: Allocator, slot: u32, promo: ?Promo) Allocator.Error!void {
        self.list.items[slot].promo = promo;
    }
    pub fn stockValue(self: *const Inventory) u64 {
        var sum: u64 = 0;
        for (self.list.items) |*i| sum +%= @as(u64, i.price_cents) * i.stock;
        return sum;
    }
    pub fn activePromos(self: *const Inventory, now: u64) u32 {
        var n: u32 = 0;
        for (self.list.items) |*i| if (i.promo) |p| {
            n += @intFromBool(p.starts_at <= now and now < p.ends_at);
        };
        return n;
    }
};

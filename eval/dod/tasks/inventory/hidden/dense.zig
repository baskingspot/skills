const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Promo = struct { starts_at: u64, ends_at: u64, code: [16]u8, percent: u8 };
pub const Item = struct { sku: u64, price_cents: u32, stock: u32, promo: ?Promo };
pub const Inventory = struct {
    rows: std.MultiArrayList(Row) = .empty,
    promos: std.array_hash_map.Auto(u32, Promo) = .empty,
    const Row = struct { sku: u64, price_cents: u32, stock: u32 };
    pub const empty: Inventory = .{};
    pub fn deinit(self: *Inventory, gpa: Allocator) void {
        self.rows.deinit(gpa);
        self.promos.deinit(gpa);
    }
    pub fn add(self: *Inventory, gpa: Allocator, item: Item) Allocator.Error!u32 {
        const slot: u32 = @intCast(self.rows.len);
        try self.rows.ensureUnusedCapacity(gpa, 1);
        if (item.promo) |p| try self.promos.put(gpa, slot, p);
        self.rows.appendAssumeCapacity(.{ .sku = item.sku, .price_cents = item.price_cents, .stock = item.stock });
        return slot;
    }
    pub fn get(self: *const Inventory, slot: u32) Item {
        const row = self.rows.get(slot);
        return .{ .sku = row.sku, .price_cents = row.price_cents, .stock = row.stock, .promo = self.promos.get(slot) };
    }
    pub fn setStock(self: *Inventory, slot: u32, stock: u32) void {
        self.rows.items(.stock)[slot] = stock;
    }
    pub fn setPromo(self: *Inventory, gpa: Allocator, slot: u32, promo: ?Promo) Allocator.Error!void {
        if (promo) |p| try self.promos.put(gpa, slot, p) else _ = self.promos.swapRemove(slot);
    }
    pub fn stockValue(self: *const Inventory) u64 {
        const s = self.rows.slice();
        var sum: u64 = 0;
        for (s.items(.price_cents), s.items(.stock)) |p, n| sum +%= @as(u64, p) * n;
        return sum;
    }
    pub fn activePromos(self: *const Inventory, now: u64) u32 {
        var n: u32 = 0;
        for (self.promos.values()) |*p| n += @intFromBool(p.starts_at <= now and now < p.ends_at);
        return n;
    }
};

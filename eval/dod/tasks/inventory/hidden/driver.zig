const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Plain = @import("plain");
const Dense = @import("dense");
const Allocator = std.mem.Allocator;

pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return c.bench(Case, Lib, Plain, Dense, count);
    try c.checked(check);
}

const count = 1_000_000;

fn item(comptime L: type, r: std.Random, percent: u32) L.Item {
    return .{
        .sku = r.int(u64),
        .price_cents = r.uintLessThan(u32, 100_000),
        .stock = r.uintLessThan(u32, 1000),
        .promo = if (r.uintLessThan(u32, 100) < percent) c.fill(L.Promo, r) else null,
    };
}

fn Case(comptime L: type) type {
    return struct {
        inventory: L.Inventory,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var inv: L.Inventory = .empty;
            for (0..count) |_| _ = try inv.add(gpa, item(L, prng.random(), 2));
            return .{ .inventory = inv };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var sum: u64 = 0;
            for (1..11) |i| {
                self.inventory.setStock(@intCast(i * 1000), @intCast(i));
                sum = sum *% 31 +% self.inventory.stockValue();
                sum = sum *% 31 +% self.inventory.activePromos(std.math.maxInt(u64) / 11 * i);
            }
            return sum;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.inventory.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    const ar = a_prng.random();
    const br = b_prng.random();
    var prng: std.Random.DefaultPrng = .init(6);
    const r = prng.random();
    var a: Lib.Inventory = .empty;
    defer a.deinit(gpa);
    var b: Plain.Inventory = .empty;
    defer b.deinit(gpa);
    if (a.stockValue() != 0 or a.activePromos(1) != 0) return error.Empty;
    for (0..4000) |i| {
        const slot = try a.add(gpa, item(Lib, ar, 30));
        if (slot != try b.add(gpa, item(Plain, br, 30)) or slot != i) return error.Slot;
        const s = r.uintAtMost(u32, slot);
        try a.setPromo(gpa, s, c.fill(?Lib.Promo, ar));
        try b.setPromo(gpa, s, c.fill(?Plain.Promo, br));
        const t = r.uintAtMost(u32, slot);
        a.setStock(t, @intCast(i));
        b.setStock(t, @intCast(i));
        try c.expectSame(a.get(s), b.get(s));
        try c.expectSame(a.get(t), b.get(t));
        if (i % 40 == 0) {
            const now = r.int(u64);
            if (a.stockValue() != b.stockValue()) return error.Value;
            if (a.activePromos(now) != b.activePromos(now)) return error.Promos;
        }
    }
}

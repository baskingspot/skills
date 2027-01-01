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

fn vehicle(comptime L: type, r: std.Random) L.Vehicle {
    var v = c.fill(L.Vehicle, r);
    v.battery_pct = r.uintAtMost(u8, 100);
    return v;
}

fn Case(comptime L: type) type {
    return struct {
        fleet: L.Fleet,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var f: L.Fleet = .empty;
            for (0..count) |_| _ = try f.add(gpa, vehicle(L, prng.random()));
            return .{ .fleet = f };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var sum: u64 = 0;
            for (1..21) |i| sum = sum * 31 +% self.fleet.countLow(@intCast(i * 5));
            return sum;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.fleet.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(7);
    var b_prng: std.Random.DefaultPrng = .init(7);
    var prng: std.Random.DefaultPrng = .init(8);
    const r = prng.random();
    var a: Lib.Fleet = .empty;
    defer a.deinit(gpa);
    var b: Plain.Fleet = .empty;
    defer b.deinit(gpa);
    if (a.countLow(255) != 0) return error.Empty;
    for (0..3000) |i| {
        const slot = try a.add(gpa, vehicle(Lib, a_prng.random()));
        if (slot != try b.add(gpa, vehicle(Plain, b_prng.random())) or slot != i) return error.Slot;
        const s = r.uintAtMost(u32, slot);
        const pct = r.uintAtMost(u8, 100);
        a.setBattery(s, pct);
        b.setBattery(s, pct);
        try c.expectSame(a.get(s), b.get(s));
        if (i % 50 == 0) try c.expectSame(a.countLow(pct), b.countLow(pct));
    }
}

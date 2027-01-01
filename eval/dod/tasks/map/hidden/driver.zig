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

// Real coordinates. An index over the globe is a fair answer, so the data has
// to stay on it.
const lat_range = 90;
const lon_range = 180;

fn coordinate(r: std.Random, range: f64) f64 {
    return (r.float(f64) * 2 - 1) * range;
}

fn vehicle(comptime L: type, r: std.Random) L.Vehicle {
    var v = c.fill(L.Vehicle, r);
    v.lat = coordinate(r, lat_range);
    v.lon = coordinate(r, lon_range);
    v.battery_pct = r.uintAtMost(u8, 100);
    return v;
}

fn Case(comptime L: type) type {
    return struct {
        fleet: L.Fleet,
        prng: std.Random.DefaultPrng,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var f: L.Fleet = .empty;
            for (0..count) |_| _ = try f.add(gpa, vehicle(L, prng.random()));
            return .{ .fleet = f, .prng = prng };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var sum: u64 = 0;
            for (0..20) |i| {
                const r = self.prng.random();
                self.fleet.move(r.uintLessThan(u32, count), coordinate(r, lat_range), coordinate(r, lon_range));
                // Half of each axis, so a quarter of the vehicles.
                const at: f64 = @floatFromInt(i);
                sum = sum *% 31 +% self.fleet.countInView(.{
                    .lat_min = at * 4 - lat_range,
                    .lat_max = at * 4,
                    .lon_min = -at * 8,
                    .lon_max = lon_range - at * 8,
                });
            }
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
    if (a.countInView(.{ .lat_min = -180, .lat_max = 180, .lon_min = -180, .lon_max = 180 }) != 0) return error.Empty;
    for (0..3000) |i| {
        const slot = try a.add(gpa, vehicle(Lib, a_prng.random()));
        if (slot != try b.add(gpa, vehicle(Plain, b_prng.random())) or slot != i) return error.Slot;
        const s = r.uintAtMost(u32, slot);
        const lat = coordinate(r, lat_range);
        const lon = coordinate(r, lon_range);
        a.move(s, lat, lon);
        b.move(s, lat, lon);
        try c.expectSame(a.get(s), b.get(s));
        // The moved vehicle sits on an edge, so both comparisons must be inclusive.
        if (i % 50 == 0) {
            if (a.countInView(.{ .lat_min = lat, .lat_max = 180, .lon_min = -180, .lon_max = lon }) !=
                b.countInView(.{ .lat_min = lat, .lat_max = 180, .lon_min = -180, .lon_max = lon })) return error.View;
        }
    }
}

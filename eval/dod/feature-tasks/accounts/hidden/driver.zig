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

const count = 400_000;
fn add(comptime L: type, gpa: Allocator, it: *L.Accounts, r: std.Random) !u32 {
    return it.add(gpa, r.int(u32), r.intRangeLessThan(i64, -1000, 1000));
}
fn hold(comptime L: type, n: u32) ?L.Hold {
    if (n % 5 == 0) return null;
    return .{ .case_number = @splat(@truncate(n >> 8)), .officer = n, .from = n / 2, .until = if (n % 2 == 0) n else null };
}

fn Case(comptime L: type) type {
    return struct {
        it: L.Accounts,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            const r = prng.random();
            var it: L.Accounts = .empty;
            for (0..count) |_| {
                const i = try add(L, gpa, &it, r);
                if (r.uintLessThan(u8, 100) == 0) try it.setHold(gpa, i, hold(L, r.int(u32)));
            }
            return .{ .it = it };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var h: u64 = 0;
            for (0..20) |k| h = h *% 31 +% c.digest(self.it.countBelow(@as(i64, @intCast(k)) * 100 - 1000));
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.it.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var ap: std.Random.DefaultPrng = .init(5);
    var bp: std.Random.DefaultPrng = .init(5);
    var prng: std.Random.DefaultPrng = .init(6);
    const r = prng.random();
    var a: Lib.Accounts = .empty;
    defer a.deinit(gpa);
    var b: Plain.Accounts = .empty;
    defer b.deinit(gpa);
    for (0..6000) |n| {
        if (n < 400) if (try add(Lib, gpa, &a, ap.random()) != try add(Plain, gpa, &b, bp.random())) return error.Index;
        const i = r.uintAtMost(u32, @intCast(@min(n, 399)));
        if (r.uintLessThan(u8, 4) == 0) {
            const v = r.int(u32);
            try a.setHold(gpa, i, hold(Lib, v));
            try b.setHold(gpa, i, hold(Plain, v));
        }
        try c.expectSame(a.holdOn(i), b.holdOn(i));
        const k = n % 20;
        if (c.digest(a.countBelow(@as(i64, @intCast(k)) * 100 - 1000)) != c.digest(b.countBelow(@as(i64, @intCast(k)) * 100 - 1000))) return error.Scan;
    }
}

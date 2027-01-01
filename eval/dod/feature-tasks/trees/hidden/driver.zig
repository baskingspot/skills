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
const texts = [_][]const u8{ "", "checked by hand", "x", "see the report from last week" };
fn add(comptime L: type, gpa: Allocator, it: *L.Trees, r: std.Random) !u32 {
    return it.add(gpa, r.int(u16), r.int(u16), r.uintLessThan(u32, 3000));
}

fn Case(comptime L: type) type {
    return struct {
        it: L.Trees,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            const r = prng.random();
            var it: L.Trees = .empty;
            for (0..count) |_| {
                const i = try add(L, gpa, &it, r);
                if (r.uintLessThan(u8, 100) == 0) try it.reportDamage(gpa, i, texts[r.int(u32) % texts.len]);
            }
            return .{ .it = it };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var h: u64 = 0;
            for (0..20) |k| h = h *% 31 +% c.digest(self.it.countTaller(@intCast(k * 150)));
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
    var a: Lib.Trees = .empty;
    defer a.deinit(gpa);
    var b: Plain.Trees = .empty;
    defer b.deinit(gpa);
    for (0..6000) |n| {
        if (n < 400) if (try add(Lib, gpa, &a, ap.random()) != try add(Plain, gpa, &b, bp.random())) return error.Index;
        const i = r.uintAtMost(u32, @intCast(@min(n, 399)));
        if (r.uintLessThan(u8, 4) == 0) {
            const v = r.int(u32);
            try a.reportDamage(gpa, i, texts[v % texts.len]);
            try b.reportDamage(gpa, i, texts[v % texts.len]);
        }
        const x = a.damage(i);
        const y = b.damage(i);
        if ((x == null) != (y == null)) return error.Null;
        if (y) |text| if (!std.mem.eql(u8, x.?, text)) return error.Text;
        const k = n % 20;
        if (c.digest(a.countTaller(@intCast(k * 150))) != c.digest(b.countTaller(@intCast(k * 150)))) return error.Scan;
    }
}

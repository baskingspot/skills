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

const count = 2_000_000;

fn session(comptime L: type, r: std.Random) L.Session {
    var s = c.fill(L.Session, r);
    // Leave room, so a submission that adds without wrapping is not wrong.
    s.bytes_in >>= 8;
    s.bytes_out >>= 8;
    return s;
}

fn Case(comptime L: type) type {
    return struct {
        sessions: L.Sessions,
        prng: std.Random.DefaultPrng,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var s: L.Sessions = .empty;
            for (0..count) |_| _ = try s.add(gpa, session(L, prng.random()));
            return .{ .sessions = s, .prng = prng };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            const r = self.prng.random();
            var sum: u64 = 0;
            for (0..500_000) |_| {
                // The next slot waits for the last result, as routing does.
                const slot = (r.int(u32) ^ @as(u32, @truncate(sum & 1))) % count;
                sum = sum *% 31 +% c.digest(self.sessions.record(slot, 64, 1500));
            }
            return sum;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.sessions.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    var prng: std.Random.DefaultPrng = .init(6);
    const r = prng.random();
    var a: Lib.Sessions = .empty;
    defer a.deinit(gpa);
    var b: Plain.Sessions = .empty;
    defer b.deinit(gpa);
    for (0..5000) |i| {
        const slot = try a.add(gpa, session(Lib, a_prng.random()));
        if (slot != try b.add(gpa, session(Plain, b_prng.random())) or slot != i) return error.Slot;
        const s = r.uintAtMost(u32, slot);
        const in = r.int(u32);
        const out = r.int(u32);
        try c.expectSame(a.record(s, in, out), b.record(s, in, out));
        const t = r.uintAtMost(u32, slot);
        try c.expectSame(a.get(t), b.get(t));
    }
}

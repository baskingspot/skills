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

const count = 20_000;

fn fill(comptime L: type, gpa: Allocator, box: *L.Outbox, r: std.Random, n: usize) !void {
    for (0..n) |i| try box.push(gpa, .{ .id = i, .recipient = r.int(u32), .expires_at = r.uintLessThan(u64, 100), .body = "on my way"[0..r.uintAtMost(usize, 9)] });
}

fn Case(comptime L: type) type {
    return struct {
        prng: std.Random.DefaultPrng,
        const Self = @This();
        pub fn setup(_: Allocator) !Self {
            return .{ .prng = .init(1) };
        }
        pub fn pass(self: *Self, gpa: Allocator) !u64 {
            var box: L.Outbox = .empty;
            defer box.deinit(gpa);
            try fill(L, gpa, &box, self.prng.random(), count);
            var h: u64 = box.expire(gpa, 50);
            for (box.pending()) |m| h = h *% 31 +% m.id;
            return h;
        }
        pub fn deinit(_: *Self, _: Allocator) void {}
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    for (0..120) |n| {
        var a: Lib.Outbox = .empty;
        defer a.deinit(gpa);
        var b: Plain.Outbox = .empty;
        defer b.deinit(gpa);
        for ([_]u64{ 0, 1, 40, 40, 80, 100 }) |now| {
            try fill(Lib, gpa, &a, a_prng.random(), n);
            try fill(Plain, gpa, &b, b_prng.random(), n);
            if (a.expire(gpa, now) != b.expire(gpa, now)) return error.Count;
            if (a.pending().len != b.pending().len) return error.Length;
            for (a.pending(), b.pending()) |x, y| {
                if (x.id != y.id or x.recipient != y.recipient or x.expires_at != y.expires_at or !std.mem.eql(u8, x.body, y.body)) return error.Message;
            }
            if (b.pending().len > 0) {
                a.remove(gpa, b.pending().len / 2);
                b.remove(gpa, b.pending().len / 2);
            }
        }
    }
}

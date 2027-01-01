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

const count = 10_000;
fn id(i: u32) u64 {
    return @as(u64, i) *% 0x9e3779b97f4a7c15;
}
fn build(comptime L: type, gpa: Allocator, n: u32) !L.Wallets {
    var out: L.Wallets = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| try out.open(gpa, id(@intCast(i)), 1000);
    return out;
}
fn transfers(comptime L: type, gpa: Allocator, r: std.Random, n: usize, wallets: u32) ![]L.Transfer {
    const out = try gpa.alloc(L.Transfer, n);
    for (out) |*t| t.* = .{ .from = id(r.uintLessThan(u32, wallets)), .to = id(r.uintLessThan(u32, wallets)), .cents = r.uintLessThan(u32, 500) };
    return out;
}
fn Case(comptime L: type) type {
    return struct {
        wallets: L.Wallets,
        batch: []L.Transfer,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .wallets = try build(L, gpa, count), .batch = try transfers(L, std.heap.page_allocator, prng.random(), count / 2, count) };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            try self.wallets.settle(gpa, self.batch);
            return @bitCast(self.wallets.balanceOf(self.batch[0].from).?);
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.wallets.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var ap: std.Random.DefaultPrng = .init(5);
    var bp: std.Random.DefaultPrng = .init(5);
    for (1..90) |n| {
        var a = try build(Lib, gpa, @intCast(n));
        defer a.deinit(gpa);
        var b = try build(Plain, gpa, @intCast(n));
        defer b.deinit(gpa);
        for (0..3) |_| {
            const x = try transfers(Lib, gpa, ap.random(), n * 2, @intCast(n));
            defer gpa.free(x);
            const y = try transfers(Plain, gpa, bp.random(), n * 2, @intCast(n));
            defer gpa.free(y);
            try a.settle(gpa, x);
            try b.settle(gpa, y);
            for (0..n) |i| if (a.balanceOf(id(@intCast(i))) != b.balanceOf(id(@intCast(i)))) return error.Balance;
        }
    }
}

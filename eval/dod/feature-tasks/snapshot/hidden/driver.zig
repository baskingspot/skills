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

const count = 5000;
fn build(comptime L: type, gpa: Allocator, r: std.Random, n: usize) !L.Snapshot {
    var out: L.Snapshot = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| {
        if (r.uintLessThan(u8, 20) == 0) continue;
        var buffer: [64]u8 = undefined;
        const path = std.fmt.bufPrint(&buffer, "src/module/part-{d}/file.zig", .{i * 7919 % 1_000_003}) catch unreachable;
        try out.add(gpa, path, if (r.uintLessThan(u8, 10) == 0) r.int(u64) else i);
    }
    return out;
}
fn Case(comptime L: type) type {
    return struct {
        old: L.Snapshot,
        new: L.Snapshot,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .old = try build(L, gpa, prng.random(), count), .new = try build(L, gpa, prng.random(), count) };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            const paths = try self.new.changedSince(gpa, &self.old);
            defer gpa.free(paths);
            var h: u64 = paths.len;
            for (paths) |p| h = h *% 31 +% p[p.len / 2] +% p.len;
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.old.deinit(gpa);
            self.new.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var ap: std.Random.DefaultPrng = .init(5);
    var bp: std.Random.DefaultPrng = .init(5);
    for (0..100) |n| {
        var ao = try build(Lib, gpa, ap.random(), n);
        defer ao.deinit(gpa);
        var an = try build(Lib, gpa, ap.random(), n + n / 4);
        defer an.deinit(gpa);
        var bo = try build(Plain, gpa, bp.random(), n);
        defer bo.deinit(gpa);
        var bn = try build(Plain, gpa, bp.random(), n + n / 4);
        defer bn.deinit(gpa);
        const x = try an.changedSince(gpa, &ao);
        defer gpa.free(x);
        const y = try bn.changedSince(gpa, &bo);
        defer gpa.free(y);
        if (x.len != y.len) return error.Length;
        for (x, y) |p, q| if (!std.mem.eql(u8, p, q)) return error.Path;
    }
}

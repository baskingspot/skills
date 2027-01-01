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

const count = 12_000;
fn build(comptime L: type, gpa: Allocator, r: std.Random, n: u32) !L.Staff {
    var out: L.Staff = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| {
        const boss: ?u64 = if (r.uintLessThan(u8, 20) == 0) null else id(r.uintLessThan(u32, n));
        try out.add(gpa, .{ .badge = id(@intCast(i)), .manager = boss, .started = 2000 });
    }
    return out;
}
fn id(i: u32) u64 {
    return @as(u64, i) *% 0x9e3779b97f4a7c15;
}
fn Case(comptime L: type) type {
    return struct {
        staff: L.Staff,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .staff = try build(L, gpa, prng.random(), count) };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            const reports = try self.staff.reportCounts(gpa);
            defer gpa.free(reports);
            var h: u64 = 0;
            for (reports) |n| h = h *% 31 +% n;
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.staff.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var ap: std.Random.DefaultPrng = .init(5);
    var bp: std.Random.DefaultPrng = .init(5);
    for (0..150) |n| {
        var a = try build(Lib, gpa, ap.random(), @intCast(n));
        defer a.deinit(gpa);
        var b = try build(Plain, gpa, bp.random(), @intCast(n));
        defer b.deinit(gpa);
        const x = try a.reportCounts(gpa);
        defer gpa.free(x);
        const y = try b.reportCounts(gpa);
        defer gpa.free(y);
        if (!std.mem.eql(u32, x, y)) return error.Counts;
    }
}

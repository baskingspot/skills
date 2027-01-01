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

const count = 6000;

fn plan(comptime L: type, gpa: Allocator, r: std.Random, n: u32, cycles: bool) !L.Plan {
    var out: L.Plan = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| {
        var needs: [3]u32 = undefined;
        var len: usize = 0;
        // Mostly the next step, so the order runs against the ids.
        for (&needs) |*need| {
            const later = n - 1 - @as(u32, @intCast(i));
            if (cycles and r.uintLessThan(u32, n * 2) == 0) {
                need.* = r.uintLessThan(u32, n);
            } else if (later > 0 and r.uintLessThan(u8, 10) < 7) {
                need.* = @as(u32, @intCast(i)) + 1 + r.uintLessThan(u32, @min(later, 3));
            } else break;
            len += 1;
        }
        _ = try out.add(gpa, 1, needs[0..len]);
    }
    return out;
}

fn Case(comptime L: type) type {
    return struct {
        plan: L.Plan,
        const Self = @This();
        pub fn setup(gpa: Allocator) !Self {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .plan = try plan(L, gpa, prng.random(), count, false) };
        }
        pub fn pass(self: *Self, gpa: Allocator) !u64 {
            const ids = try self.plan.order(gpa);
            defer gpa.free(ids);
            var h: u64 = 0;
            for (ids) |id| h = h *% 31 +% id;
            return h;
        }
        pub fn deinit(self: *Self, gpa: Allocator) void {
            self.plan.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    for (0..600) |i| {
        const n: u32 = @intCast(i % 40);
        var a = try plan(Lib, gpa, a_prng.random(), n, i % 2 == 0);
        defer a.deinit(gpa);
        var b = try plan(Plain, gpa, b_prng.random(), n, i % 2 == 0);
        defer b.deinit(gpa);
        const want = b.order(gpa) catch |e| {
            if (e != error.Cycle) return e;
            if (a.order(gpa)) |_| return error.MissedCycle else |got| if (got != error.Cycle) return got;
            continue;
        };
        defer gpa.free(want);
        const got = try a.order(gpa);
        defer gpa.free(got);
        if (!std.mem.eql(u32, got, want)) return error.Order;
    }
}

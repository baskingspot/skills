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

fn calendar(comptime L: type, gpa: Allocator, r: std.Random, n: usize, minutes: u32) !L.Calendar {
    var out: L.Calendar = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |_| {
        const start = r.uintLessThan(u32, minutes);
        try out.add(gpa, .{ .start = start, .end = start + r.intRangeAtMost(u32, 1, 240), .party = 2 });
    }
    return out;
}

fn Case(comptime L: type) type {
    return struct {
        calendar: L.Calendar,
        const Self = @This();
        pub fn setup(gpa: Allocator) !Self {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .calendar = try calendar(L, gpa, prng.random(), count, 1_000_000) };
        }
        pub fn pass(self: *Self, gpa: Allocator) !u64 {
            const peak = (try self.calendar.busiest(gpa)).?;
            return @as(u64, peak.minute) * 1000 + peak.count;
        }
        pub fn deinit(self: *Self, gpa: Allocator) void {
            self.calendar.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    for (0..400) |i| {
        var a = try calendar(Lib, gpa, a_prng.random(), i % 50, 600);
        defer a.deinit(gpa);
        var b = try calendar(Plain, gpa, b_prng.random(), i % 50, 600);
        defer b.deinit(gpa);
        const x = try a.busiest(gpa);
        const y = try b.busiest(gpa);
        if ((x == null) != (y == null)) return error.Null;
        if (y) |peak| if (x.?.minute != peak.minute or x.?.count != peak.count) return error.Peak;
    }
}

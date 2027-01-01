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
fn sku(buffer: []u8, i: usize) []const u8 {
    return std.fmt.bufPrint(buffer, "SKU-{d:0>7}", .{i * 7919 % 1_000_003}) catch unreachable;
}
fn build(comptime L: type, gpa: Allocator, n: usize) !L.Catalog {
    var out: L.Catalog = .empty;
    errdefer out.deinit(gpa);
    var buffer: [32]u8 = undefined;
    for (0..n) |i| try out.add(gpa, sku(&buffer, i), @intCast(i % 900 + 1));
    return out;
}
fn lines(comptime L: type, gpa: Allocator, r: std.Random, n: usize, products: usize) ![]L.Line {
    const out = try gpa.alloc(L.Line, n);
    for (out) |*line| {
        var buffer: [32]u8 = undefined;
        line.* = .{ .sku = try gpa.dupe(u8, sku(&buffer, r.uintLessThan(usize, products))), .quantity = r.uintLessThan(u32, 50) };
    }
    return out;
}
fn Case(comptime L: type) type {
    return struct {
        catalog: L.Catalog,
        order: []L.Line,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .catalog = try build(L, gpa, count), .order = try lines(L, std.heap.page_allocator, prng.random(), count, count) };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            return self.catalog.total(gpa, self.order);
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.catalog.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var ap: std.Random.DefaultPrng = .init(5);
    var bp: std.Random.DefaultPrng = .init(5);
    for (0..80) |n| {
        var a = try build(Lib, gpa, n);
        defer a.deinit(gpa);
        var b = try build(Plain, gpa, n);
        defer b.deinit(gpa);
        // Now and then a line names a product that does not exist.
        const reach = if (n % 3 == 0) n + 2 else @max(n, 1);
        const want = b.total(gpa, try lines(Plain, arena, bp.random(), n, reach));
        const got = a.total(gpa, try lines(Lib, arena, ap.random(), n, reach));
        if (want) |w| {
            if (try got != w) return error.Total;
        } else |_| if (got) |_| return error.MissedUnknown else |e| if (e != error.UnknownSku) return e;
    }
}

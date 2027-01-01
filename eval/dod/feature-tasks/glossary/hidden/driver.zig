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
fn term(buffer: []u8, i: usize) []const u8 {
    return std.fmt.bufPrint(buffer, "term{d:0>7}", .{i * 7919 % 1_000_003}) catch unreachable;
}
fn build(comptime L: type, gpa: Allocator, n: usize) !L.Glossary {
    var out: L.Glossary = .empty;
    errdefer out.deinit(gpa);
    var buffer: [32]u8 = undefined;
    // Every other term has a translation.
    for (0..n) |i| try out.add(gpa, term(&buffer, i * 2), "ord");
    return out;
}
fn words(gpa: Allocator, r: std.Random, n: usize, reach: usize) ![]const []const u8 {
    const out = try gpa.alloc([]const u8, n);
    for (out) |*w| {
        var buffer: [32]u8 = undefined;
        w.* = try gpa.dupe(u8, term(&buffer, r.uintLessThan(usize, reach)));
    }
    return out;
}
fn Case(comptime L: type) type {
    return struct {
        glossary: L.Glossary,
        text: []const []const u8,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .glossary = try build(L, gpa, count), .text = try words(std.heap.page_allocator, prng.random(), count, count * 2) };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            const out = try self.glossary.untranslated(gpa, self.text);
            defer gpa.free(out);
            var h: u64 = out.len;
            for (out) |w| h = h *% 31 +% w[w.len - 1];
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.glossary.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    var prng: std.Random.DefaultPrng = .init(5);
    for (0..90) |n| {
        var a = try build(Lib, gpa, n);
        defer a.deinit(gpa);
        var b = try build(Plain, gpa, n);
        defer b.deinit(gpa);
        const text = try words(arena_state.allocator(), prng.random(), n * 2, n * 2 + 1);
        const x = try a.untranslated(gpa, text);
        defer gpa.free(x);
        const y = try b.untranslated(gpa, text);
        defer gpa.free(y);
        if (x.len != y.len) return error.Length;
        for (x, y) |p, q| if (!std.mem.eql(u8, p, q)) return error.Word;
    }
}

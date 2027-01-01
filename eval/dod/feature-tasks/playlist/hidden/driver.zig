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

const count = 8000;
fn id(i: usize) u64 {
    return @as(u64, i) *% 0x9e3779b97f4a7c15;
}
fn build(comptime L: type, gpa: Allocator, n: usize) !L.Playlist {
    var out: L.Playlist = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| try out.add(gpa, .{ .id = id(i), .seconds = @intCast(i % 400), .plays = @intCast(i) });
    return out;
}
fn shuffled(gpa: Allocator, r: std.Random, n: usize) ![]u64 {
    const ids = try gpa.alloc(u64, n);
    for (ids, 0..) |*x, i| x.* = id(i);
    r.shuffle(u64, ids);
    return ids;
}
fn Case(comptime L: type) type {
    return struct {
        playlist: L.Playlist,
        orders: [2][]u64,
        turn: usize = 0,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            const scratch = std.heap.page_allocator;
            return .{ .playlist = try build(L, gpa, count), .orders = .{ try shuffled(scratch, prng.random(), count), try shuffled(scratch, prng.random(), count) } };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            try self.playlist.arrange(gpa, self.orders[self.turn % 2]);
            self.turn += 1;
            var h: u64 = 0;
            for (0..count) |i| h = h *% 31 +% self.playlist.at(i).plays;
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.playlist.deinit(gpa);
        }
    };
}
fn check(gpa: Allocator) !void {
    var prng: std.Random.DefaultPrng = .init(5);
    for (0..120) |n| {
        var a = try build(Lib, gpa, n);
        defer a.deinit(gpa);
        for (0..3) |_| {
            const ids = try shuffled(gpa, prng.random(), n);
            defer gpa.free(ids);
            try a.arrange(gpa, ids);
            if (a.len() != n) return error.Length;
            for (ids, 0..) |want, i| {
                const t = a.at(i);
                if (t.id != want or id(t.plays) != want or t.seconds != t.plays % 400) return error.Track;
                if (a.indexOf(want) != i) return error.Index;
            }
        }
    }
}

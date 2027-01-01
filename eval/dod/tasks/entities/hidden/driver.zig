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

const count = 200_000;

fn Case(comptime L: type) type {
    return struct {
        world: L.World,
        handles: []L.Handle,
        prng: std.Random.DefaultPrng,
        const scratch = std.heap.page_allocator;
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var w: L.World = .empty;
            // The caller's handles are not the world's memory, so they are not counted.
            const handles = try scratch.alloc(L.Handle, count);
            for (handles) |*h| h.* = try w.add(gpa, c.fill(L.Entity, prng.random()));
            return .{ .world = w, .handles = handles, .prng = prng };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            const r = self.prng.random();
            var sum: u64 = 0;
            for (0..20) |_| {
                for (0..300) |_| {
                    const h = &self.handles[r.uintLessThan(u32, count)];
                    const old = h.*;
                    if (!self.world.remove(old)) return error.Remove;
                    h.* = try self.world.add(gpa, c.fill(L.Entity, r));
                    if (self.world.get(old) != null) return error.Stale;
                }
                for (0..300) |_| {
                    const e = self.world.get(self.handles[r.uintLessThan(u32, count)]) orelse return error.Gone;
                    sum = sum *% 31 +% c.digest(e.x);
                }
                self.world.step(0.25);
            }
            return sum;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.world.deinit(gpa);
            scratch.free(self.handles);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    var prng: std.Random.DefaultPrng = .init(6);
    const r = prng.random();
    var a: Lib.World = .empty;
    defer a.deinit(gpa);
    var b: Plain.World = .empty;
    defer b.deinit(gpa);
    // Every handle ever issued stays here, so most of them end up stale.
    var ah: std.ArrayList(Lib.Handle) = .empty;
    defer ah.deinit(gpa);
    var bh: std.ArrayList(Plain.Handle) = .empty;
    defer bh.deinit(gpa);
    a.step(1);
    if (a.count() != 0) return error.Empty;
    for (0..30_000) |_| {
        const roll = r.uintLessThan(u8, 10);
        if (ah.items.len == 0 or (roll < 4 and a.count() < 300)) {
            try ah.append(gpa, try a.add(gpa, c.fill(Lib.Entity, a_prng.random())));
            try bh.append(gpa, try b.add(gpa, c.fill(Plain.Entity, b_prng.random())));
        }
        // Lean toward recent handles, or nearly every pick is stale.
        const n: u32 = @intCast(ah.items.len);
        const i = if (r.boolean()) r.uintLessThan(u32, n) else n - 1 - r.uintLessThan(u32, @min(n, 400));
        if (roll >= 4 and roll < 8) {
            if (a.remove(ah.items[i]) != b.remove(bh.items[i])) return error.Remove;
        } else if (roll == 9) {
            a.step(0.5);
            b.step(0.5);
        }
        try c.expectSame(a.get(ah.items[i]), b.get(bh.items[i]));
        if (a.count() != b.count()) return error.Count;
    }
}

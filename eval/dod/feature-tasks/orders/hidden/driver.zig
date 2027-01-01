const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Plain = @import("plain");
const Dense = @import("dense");
const Allocator = std.mem.Allocator;

pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return;
    try c.checked(check);
}

fn check(gpa: Allocator) !void {
    var prng: std.Random.DefaultPrng = .init(5);
    const r = prng.random();
    var a: Lib.Orders = .empty;
    defer a.deinit(gpa);
    if (a.latestDelivery() != null) return error.Empty;
    var latest: u64 = 0;
    var total: u64 = 0;
    for (0..500) |i| {
        const at = r.uintLessThan(u64, 1 << 40);
        const cents = r.int(u32);
        if (try a.add(gpa, .{ .customer = @intCast(i), .cents = cents, .deliver_at = at }) != i) return error.Index;
        latest = @max(latest, at);
        total += cents;
        if (a.latestDelivery() != latest or a.totalCents() != total) return error.Value;
        const got = a.get(@intCast(i / 2));
        if (got.customer != i / 2) return error.Order;
        if (a.get(@intCast(i)).deliver_at != at) return error.DeliverAt;
    }
}

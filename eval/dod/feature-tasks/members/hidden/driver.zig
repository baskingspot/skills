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
    var a: Lib.Members = .empty;
    defer a.deinit(gpa);
    var want: [200]?[16]u8 = @splat(null);
    for (0..want.len) |i| if (try a.add(gpa, @splat(@intCast(i)), @intCast(i)) != i) return error.Number;
    for (0..5000) |_| {
        const n = r.uintLessThan(u32, want.len);
        if (r.boolean()) {
            want[n] = if (r.uintLessThan(u8, 4) == 0) null else @splat(r.int(u8));
            try a.setNickname(gpa, n, want[n]);
        }
        try c.expectSame(a.nicknameOf(n), want[n]);
        if (a.get(n).joined != n or a.get(n).name[3] != n) return error.Member;
    }
}

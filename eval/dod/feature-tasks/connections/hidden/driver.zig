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

const count = 500_000;
const reasons = [_][]const u8{ "", "timed out", "protocol error: unexpected frame", "reset by peer" };

fn Case(comptime L: type) type {
    return struct {
        conns: L.Connections,
        const Self = @This();
        pub fn setup(gpa: Allocator) !Self {
            var prng: std.Random.DefaultPrng = .init(1);
            const r = prng.random();
            var conns: L.Connections = .empty;
            for (0..count) |i| {
                const slot = try conns.add(gpa, i, r.int(u32), r.uintLessThan(u64, 1000));
                if (r.uintLessThan(u8, 100) == 0) try conns.fail(gpa, slot, reasons[i % reasons.len]);
            }
            return .{ .conns = conns };
        }
        pub fn pass(self: *Self, _: Allocator) !u64 {
            var h: u64 = 0;
            for (1..21) |i| h = h *% 31 +% self.conns.countIdle(i * 50);
            return h;
        }
        pub fn deinit(self: *Self, gpa: Allocator) void {
            self.conns.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var prng: std.Random.DefaultPrng = .init(5);
    const r = prng.random();
    var a: Lib.Connections = .empty;
    defer a.deinit(gpa);
    var b: Plain.Connections = .empty;
    defer b.deinit(gpa);
    var n: u32 = 0;
    for (0..20_000) |_| {
        const now = r.uintLessThan(u64, 1000);
        if (n == 0 or (n < 300 and r.uintLessThan(u8, 6) == 0)) {
            if (try a.add(gpa, n, 1, now) != try b.add(gpa, n, 1, now)) return error.Slot;
            n += 1;
        }
        const slot = r.uintLessThan(u32, n);
        switch (r.uintLessThan(u8, 6)) {
            0 => {
                a.touch(slot, now);
                b.touch(slot, now);
            },
            1 => {
                var buffer: [200]u8 = undefined;
                const reason = buffer[0 .. r.uintAtMost(usize, 4) * 50];
                for (reason) |*ch| ch.* = r.int(u8);
                try a.fail(gpa, slot, reason);
                try b.fail(gpa, slot, reason);
                @memset(&buffer, 0);
            },
            2 => if (r.uintLessThan(u8, 4) == 0) {
                a.close(slot);
                b.close(slot);
            },
            else => {},
        }
        if (a.countIdle(now) != b.countIdle(now) or a.isOpen(slot) != b.isOpen(slot)) return error.Count;
        const x = a.failure(slot);
        const y = b.failure(slot);
        if ((x == null) != (y == null)) return error.Failure;
        if (y) |reason| if (!std.mem.eql(u8, x.?, reason)) return error.Reason;
    }
}

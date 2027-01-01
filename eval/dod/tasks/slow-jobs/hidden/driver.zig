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
        jobs: L.Jobs,
        prng: std.Random.DefaultPrng,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            const r = prng.random();
            var j: L.Jobs = .empty;
            for (0..count) |_| {
                var job = c.fill(L.Job, r);
                job.remaining = r.intRangeAtMost(u32, 1, 100_000);
                _ = try j.add(gpa, job);
            }
            for (0..count) |id| if (r.uintLessThan(u32, 100) < 15) try j.start(gpa, @intCast(id));
            return .{ .jobs = j, .prng = prng };
        }
        pub fn pass(self: *@This(), gpa: Allocator) !u64 {
            const r = self.prng.random();
            var done: u64 = 0;
            for (0..50) |_| {
                for (0..20) |_| {
                    try self.jobs.start(gpa, r.uintLessThan(u32, count));
                    self.jobs.pause(r.uintLessThan(u32, count));
                }
                done = done * 31 +% self.jobs.tick();
            }
            return done;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.jobs.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var prng: std.Random.DefaultPrng = .init(3);
    const r = prng.random();
    var a: Lib.Jobs = .empty;
    defer a.deinit(gpa);
    var b: Plain.Jobs = .empty;
    defer b.deinit(gpa);
    if (a.tick() != 0) return error.Empty;
    var n: u32 = 0;
    for (0..20_000) |_| {
        switch (r.uintLessThan(u8, 8)) {
            0 => if (n < 500) {
                const job: Plain.Job = .{ .remaining = r.intRangeAtMost(u32, 1, 40), .owner = r.int(u32), .created_at = r.int(u64), .deadline = r.int(u64), .cost = r.int(u64) };
                const id = try a.add(gpa, .{ .remaining = job.remaining, .owner = job.owner, .created_at = job.created_at, .deadline = job.deadline, .cost = job.cost });
                if (id != try b.add(gpa, job) or id != n) return error.Id;
                n += 1;
            },
            1...3 => if (n > 0) {
                const id = r.uintLessThan(u32, n);
                try a.start(gpa, id);
                try b.start(gpa, id);
            },
            4, 5 => if (n > 0) {
                const id = r.uintLessThan(u32, n);
                a.pause(id);
                b.pause(id);
            },
            else => if (a.tick() != b.tick()) return error.Tick,
        }
        if (n > 0) {
            const id = r.uintLessThan(u32, n);
            try c.expectSame(a.get(id), b.get(id));
            if (a.isRunning(id) != b.isRunning(id)) return error.Running;
        }
    }
}

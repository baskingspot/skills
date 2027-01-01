//! Jobs tracked by a scheduler, with an active list so ticking only visits
//! running jobs.

const std = @import("std");
const assert = std.debug.assert;
const math = std.math;
const testing = std.testing;
const Allocator = std.mem.Allocator;

pub const Job = struct {
    remaining: u32,
    owner: u32,
    created_at: u64,
    deadline: u64,
    cost: u64,
};

pub const Jobs = struct {
    const not_running: u32 = math.maxInt(u32);

    const Entry = struct {
        job: Job,
        running_pos: u32,
    };

    entries: std.ArrayList(Entry),
    running: std.ArrayList(u32),

    pub const empty: Jobs = .{
        .entries = .empty,
        .running = .empty,
    };

    pub fn deinit(self: *Jobs, gpa: Allocator) void {
        self.entries.deinit(gpa);
        self.running.deinit(gpa);
        self.* = .empty;
    }

    /// Adds a paused job and returns its id. Ids count up from 0. `remaining` is at least 1.
    pub fn add(self: *Jobs, gpa: Allocator, job: Job) Allocator.Error!u32 {
        assert(job.remaining >= 1);
        const id: u32 = @intCast(self.entries.items.len);
        try self.entries.append(gpa, .{ .job = job, .running_pos = not_running });
        return id;
    }

    /// The job, with its current `remaining`.
    pub fn get(self: *const Jobs, id: u32) Job {
        return self.entries.items[id].job;
    }

    pub fn isRunning(self: *const Jobs, id: u32) bool {
        return self.entries.items[id].running_pos != not_running;
    }

    /// Starts a paused job. Does nothing if it is running or has finished.
    pub fn start(self: *Jobs, gpa: Allocator, id: u32) Allocator.Error!void {
        const entry = &self.entries.items[id];
        if (entry.job.remaining == 0 or entry.running_pos != not_running) return;

        const pos: u32 = @intCast(self.running.items.len);
        try self.running.append(gpa, id);
        entry.running_pos = pos;
    }

    /// Pauses a running job. Does nothing if it is not running.
    pub fn pause(self: *Jobs, id: u32) void {
        const entry = &self.entries.items[id];
        const pos = entry.running_pos;
        if (pos == not_running) return;

        const removed = self.running.swapRemove(pos);
        assert(removed == id);
        entry.running_pos = not_running;
        if (pos < self.running.items.len) {
            const moved_id = self.running.items[pos];
            self.entries.items[moved_id].running_pos = pos;
        }
    }

    /// Subtracts 1 from `remaining` on every running job. A job that reaches 0
    /// has finished and stops running. Returns how many finished.
    pub fn tick(self: *Jobs) u32 {
        var finished: u32 = 0;
        var i: u32 = 0;
        while (@as(usize, i) < self.running.items.len) {
            const id = self.running.items[i];
            const entry = &self.entries.items[id];
            entry.job.remaining -= 1;
            if (entry.job.remaining != 0) {
                i += 1;
                continue;
            }

            finished += 1;
            const removed = self.running.swapRemove(i);
            assert(removed == id);
            entry.running_pos = not_running;
            if (i < self.running.items.len) {
                const moved_id = self.running.items[i];
                self.entries.items[moved_id].running_pos = i;
            }
        }
        return finished;
    }
};

const testing_allocator = testing.allocator;

test "add assigns increasing ids and leaves jobs paused" {
    var jobs: Jobs = .empty;
    defer jobs.deinit(testing_allocator);

    const first: Job = .{
        .remaining = 3,
        .owner = 7,
        .created_at = 100,
        .deadline = 200,
        .cost = 50,
    };
    const second: Job = .{
        .remaining = 1,
        .owner = 9,
        .created_at = 101,
        .deadline = 202,
        .cost = 60,
    };

    try testing.expectEqual(@as(u32, 0), try jobs.add(testing_allocator, first));
    try testing.expectEqual(@as(u32, 1), try jobs.add(testing_allocator, second));
    try testing.expectEqual(first, jobs.get(0));
    try testing.expectEqual(second, jobs.get(1));
    try testing.expect(!jobs.isRunning(0));
    try testing.expect(!jobs.isRunning(1));
    try testing.expectEqual(@as(u32, 0), jobs.tick());
    try testing.expectEqual(first, jobs.get(0));
}

test "start and pause update running state without double insertion" {
    var jobs: Jobs = .empty;
    defer jobs.deinit(testing_allocator);

    const id = try jobs.add(testing_allocator, .{
        .remaining = 2,
        .owner = 1,
        .created_at = 10,
        .deadline = 20,
        .cost = 30,
    });

    try jobs.start(testing_allocator, id);
    try jobs.start(testing_allocator, id);
    try testing.expect(jobs.isRunning(id));

    jobs.pause(id);
    jobs.pause(id);
    try testing.expect(!jobs.isRunning(id));
    try testing.expectEqual(@as(u32, 0), jobs.tick());
    try testing.expectEqual(@as(u32, 2), jobs.get(id).remaining);

    try jobs.start(testing_allocator, id);
    try testing.expect(jobs.isRunning(id));
    try testing.expectEqual(@as(u32, 0), jobs.tick());
    try testing.expectEqual(@as(u32, 1), jobs.get(id).remaining);
    try testing.expect(jobs.isRunning(id));
}

test "tick only advances running jobs and removes finished ones" {
    var jobs: Jobs = .empty;
    defer jobs.deinit(testing_allocator);

    const a = try jobs.add(testing_allocator, .{
        .remaining = 2,
        .owner = 0,
        .created_at = 0,
        .deadline = 0,
        .cost = 0,
    });
    const b = try jobs.add(testing_allocator, .{
        .remaining = 1,
        .owner = 0,
        .created_at = 0,
        .deadline = 0,
        .cost = 0,
    });
    const c = try jobs.add(testing_allocator, .{
        .remaining = 3,
        .owner = 0,
        .created_at = 0,
        .deadline = 0,
        .cost = 0,
    });

    try jobs.start(testing_allocator, a);
    try jobs.start(testing_allocator, b);
    try jobs.start(testing_allocator, c);

    try testing.expectEqual(@as(u32, 1), jobs.tick());
    try testing.expectEqual(@as(u32, 1), jobs.get(a).remaining);
    try testing.expectEqual(@as(u32, 0), jobs.get(b).remaining);
    try testing.expect(!jobs.isRunning(b));
    try testing.expectEqual(@as(u32, 2), jobs.get(c).remaining);

    // A finished job cannot be restarted.
    try jobs.start(testing_allocator, b);
    try testing.expect(!jobs.isRunning(b));

    // Pausing after a swap removal still removes the right job.
    jobs.pause(a);
    try testing.expect(!jobs.isRunning(a));
    try testing.expect(jobs.isRunning(c));

    try testing.expectEqual(@as(u32, 0), jobs.tick());
    try testing.expectEqual(@as(u32, 1), jobs.get(a).remaining);
    try testing.expectEqual(@as(u32, 1), jobs.get(c).remaining);

    try testing.expectEqual(@as(u32, 1), jobs.tick());
    try testing.expectEqual(@as(u32, 0), jobs.get(c).remaining);
    try testing.expect(!jobs.isRunning(c));
    try testing.expectEqual(@as(u32, 0), jobs.tick());
}

test "allocation failure leaves add and start unchanged" {
    var failing: testing.FailingAllocator = .init(testing.allocator, .{ .fail_index = 0 });
    const gpa = failing.allocator();
    var jobs: Jobs = .empty;
    defer jobs.deinit(gpa);

    const job: Job = .{
        .remaining = 1,
        .owner = 2,
        .created_at = 3,
        .deadline = 4,
        .cost = 5,
    };
    try testing.expectError(error.OutOfMemory, jobs.add(gpa, job));

    failing.fail_index = 1;
    const id = try jobs.add(gpa, job);

    try testing.expectError(error.OutOfMemory, jobs.start(gpa, id));
    try testing.expect(!jobs.isRunning(id));
    try testing.expectEqual(@as(u32, 0), jobs.tick());
    try testing.expectEqual(job, jobs.get(id));

    failing.fail_index = math.maxInt(usize);
    try jobs.start(gpa, id);
    try testing.expect(jobs.isRunning(id));
    try testing.expectEqual(@as(u32, 1), jobs.tick());
    try testing.expectEqual(@as(u32, 0), jobs.get(id).remaining);
}

test "active list stays consistent across many swaps" {
    var jobs: Jobs = .empty;
    defer jobs.deinit(testing_allocator);

    const count: u32 = 256;
    var id: u32 = 0;
    while (id < count) : (id += 1) {
        _ = try jobs.add(testing_allocator, .{
            .remaining = 100,
            .owner = id,
            .created_at = id,
            .deadline = id,
            .cost = id,
        });
    }

    id = 0;
    while (id < count) : (id += 1) {
        if (id % 3 == 0) try jobs.start(testing_allocator, id);
    }

    // Pause from the middle to force swap-removals.
    id = 0;
    while (id < count) : (id += 1) {
        if (id % 6 == 0) jobs.pause(id);
    }

    var running: u32 = 0;
    id = 0;
    while (id < count) : (id += 1) {
        if (jobs.isRunning(id)) {
            running += 1;
            try testing.expect(id % 3 == 0 and id % 6 != 0);
        }
    }

    try testing.expectEqual(count / 3 - count / 6, running);
    try testing.expectEqual(@as(u32, 0), jobs.tick());

    id = 0;
    while (id < count) : (id += 1) {
        const expected: u32 = if (id % 3 == 0 and id % 6 != 0) 99 else 100;
        try testing.expectEqual(expected, jobs.get(id).remaining);
    }
}

const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Job = struct { remaining: u32, owner: u32, created_at: u64, deadline: u64, cost: u64 };
pub const Jobs = struct {
    list: std.ArrayList(Slot) = .empty,
    const Slot = struct { job: Job, running: bool };
    pub const empty: Jobs = .{};
    pub fn deinit(self: *Jobs, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn add(self: *Jobs, gpa: Allocator, job: Job) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .job = job, .running = false });
        return @intCast(self.list.items.len - 1);
    }
    pub fn get(self: *const Jobs, id: u32) Job {
        return self.list.items[id].job;
    }
    pub fn isRunning(self: *const Jobs, id: u32) bool {
        return self.list.items[id].running;
    }
    pub fn start(self: *Jobs, _: Allocator, id: u32) Allocator.Error!void {
        const s = &self.list.items[id];
        if (s.job.remaining > 0) s.running = true;
    }
    pub fn pause(self: *Jobs, id: u32) void {
        self.list.items[id].running = false;
    }
    pub fn tick(self: *Jobs) u32 {
        var done: u32 = 0;
        for (self.list.items) |*s| if (s.running) {
            s.job.remaining -= 1;
            if (s.job.remaining == 0) {
                s.running = false;
                done += 1;
            }
        };
        return done;
    }
};

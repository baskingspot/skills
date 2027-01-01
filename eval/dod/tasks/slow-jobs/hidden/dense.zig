const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Job = struct { remaining: u32, owner: u32, created_at: u64, deadline: u64, cost: u64 };
pub const Jobs = struct {
    jobs: std.ArrayList(Job) = .empty,
    /// Position in the two running arrays, or `none`.
    position: std.ArrayList(u32) = .empty,
    remaining: std.ArrayList(u32) = .empty,
    ids: std.ArrayList(u32) = .empty,
    const none = std.math.maxInt(u32);
    pub const empty: Jobs = .{};
    pub fn deinit(self: *Jobs, gpa: Allocator) void {
        self.jobs.deinit(gpa);
        self.position.deinit(gpa);
        self.remaining.deinit(gpa);
        self.ids.deinit(gpa);
    }
    pub fn add(self: *Jobs, gpa: Allocator, job: Job) Allocator.Error!u32 {
        try self.position.ensureUnusedCapacity(gpa, 1);
        try self.jobs.append(gpa, job);
        self.position.appendAssumeCapacity(none);
        return @intCast(self.jobs.items.len - 1);
    }
    pub fn get(self: *const Jobs, id: u32) Job {
        var job = self.jobs.items[id];
        const p = self.position.items[id];
        if (p != none) job.remaining = self.remaining.items[p];
        return job;
    }
    pub fn isRunning(self: *const Jobs, id: u32) bool {
        return self.position.items[id] != none;
    }
    pub fn start(self: *Jobs, gpa: Allocator, id: u32) Allocator.Error!void {
        if (self.isRunning(id) or self.jobs.items[id].remaining == 0) return;
        try self.remaining.ensureUnusedCapacity(gpa, 1);
        try self.ids.append(gpa, id);
        self.remaining.appendAssumeCapacity(self.jobs.items[id].remaining);
        self.position.items[id] = @intCast(self.ids.items.len - 1);
    }
    pub fn pause(self: *Jobs, id: u32) void {
        if (self.isRunning(id)) self.removeAt(self.position.items[id]);
    }
    fn removeAt(self: *Jobs, p: u32) void {
        const id = self.ids.items[p];
        self.jobs.items[id].remaining = self.remaining.items[p];
        self.position.items[id] = none;
        _ = self.ids.swapRemove(p);
        _ = self.remaining.swapRemove(p);
        if (p < self.ids.items.len) self.position.items[self.ids.items[p]] = p;
    }
    pub fn tick(self: *Jobs) u32 {
        var zeros: u32 = 0;
        for (self.remaining.items) |*r| {
            r.* -= 1;
            zeros += @intFromBool(r.* == 0);
        }
        if (zeros == 0) return 0;
        var p: u32 = @intCast(self.remaining.items.len);
        while (p > 0) {
            p -= 1;
            if (self.remaining.items[p] == 0) self.removeAt(p);
        }
        return zeros;
    }
};

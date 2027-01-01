//! The build steps of one project and what each one waits for.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Id = u32;

/// Owns a copy of every dependency list.
pub const Plan = struct {
    steps: std.ArrayList(Step),

    const Step = struct { cost: u32, needs: []const Id };

    pub const empty: Plan = .{ .steps = .empty };

    pub fn deinit(self: *Plan, gpa: Allocator) void {
        for (self.steps.items) |step| gpa.free(step.needs);
        self.steps.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the step's id. Ids count up from 0. `needs` may name steps that
    /// are added later.
    pub fn add(self: *Plan, gpa: Allocator, cost: u32, needs: []const Id) Allocator.Error!Id {
        try self.steps.ensureUnusedCapacity(gpa, 1);
        self.steps.appendAssumeCapacity(.{ .cost = cost, .needs = try gpa.dupe(Id, needs) });
        return @intCast(self.steps.items.len - 1);
    }

    /// The cost of every step together.
    pub fn totalCost(self: *const Plan) u64 {
        var total: u64 = 0;
        for (self.steps.items) |step| total += step.cost;
        return total;
    }

    fn lower(_: void, a: Id, b: Id) std.math.Order {
        return std.math.order(a, b);
    }
    pub fn order(self: *const Plan, gpa: Allocator) error{ OutOfMemory, Cycle }![]Id {
        const steps = self.steps.items;
        const out = try gpa.alloc(Id, steps.len);
        errdefer gpa.free(out);
        // Who waits for each step: a counting sort of the edges by what they need.
        const waiting = try gpa.alloc(u32, steps.len);
        defer gpa.free(waiting);
        const first = try gpa.alloc(u32, steps.len + 2);
        defer gpa.free(first);
        @memset(first, 0);
        for (steps, waiting) |step, *w| {
            w.* = @intCast(step.needs.len);
            for (step.needs) |need| first[need + 2] += 1;
        }
        for (first[1..], first[0 .. first.len - 1]) |*to, from| to.* += from;
        const waiters = try gpa.alloc(Id, first[first.len - 1]);
        defer gpa.free(waiters);
        for (steps, 0..) |step, id| for (step.needs) |need| {
            waiters[first[need + 1]] = @intCast(id);
            first[need + 1] += 1;
        };
        var ready: std.PriorityQueue(Id, void, lower) = .empty;
        defer ready.deinit(gpa);
        for (waiting, 0..) |w, id| if (w == 0) try ready.push(gpa, @intCast(id));
        for (out) |*slot| {
            slot.* = ready.pop() orelse return error.Cycle;
            for (waiters[first[slot.*]..first[slot.* + 1]]) |id| {
                waiting[id] -= 1;
                if (waiting[id] == 0) try ready.push(gpa, id);
            }
        }
        return out;
    }
};

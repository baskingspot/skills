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

    pub fn order(self: *const Plan, gpa: Allocator) error{ OutOfMemory, Cycle }![]Id {
        const steps = self.steps.items;
        const out = try gpa.alloc(Id, steps.len);
        errdefer gpa.free(out);
        const done = try gpa.alloc(bool, steps.len);
        defer gpa.free(done);
        @memset(done, false);
        for (out) |*slot| {
            slot.* = for (steps, 0..) |step, id| {
                if (done[id]) continue;
                for (step.needs) |need| {
                    if (!done[need]) break;
                } else break @intCast(id);
            } else return error.Cycle;
            done[slot.*] = true;
        }
        return out;
    }
};

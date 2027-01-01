const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Entity = struct { x: f32, y: f32, vx: f32, vy: f32, hp: u32, team: u8, name: [15]u8 };
pub const Handle = struct { slot: u32, generation: u32 };
pub const World = struct {
    slots: std.ArrayList(Slot) = .empty,
    free: std.ArrayList(u32) = .empty,
    live: u32 = 0,
    const Slot = struct { entity: ?Entity, generation: u32 };
    pub const empty: World = .{};
    pub fn deinit(self: *World, gpa: Allocator) void {
        self.slots.deinit(gpa);
        self.free.deinit(gpa);
    }
    pub fn add(self: *World, gpa: Allocator, e: Entity) Allocator.Error!Handle {
        if (self.free.pop()) |slot| {
            const s = &self.slots.items[slot];
            s.entity = e;
            self.live += 1;
            return .{ .slot = slot, .generation = s.generation };
        }
        try self.slots.append(gpa, .{ .entity = e, .generation = 0 });
        try self.free.ensureTotalCapacity(gpa, self.slots.items.len);
        self.live += 1;
        return .{ .slot = @intCast(self.slots.items.len - 1), .generation = 0 };
    }
    pub fn remove(self: *World, h: Handle) bool {
        const s = &self.slots.items[h.slot];
        if (s.generation != h.generation or s.entity == null) return false;
        s.entity = null;
        s.generation += 1;
        self.free.appendAssumeCapacity(h.slot);
        self.live -= 1;
        return true;
    }
    pub fn get(self: *const World, h: Handle) ?Entity {
        const s = &self.slots.items[h.slot];
        return if (s.generation == h.generation) s.entity else null;
    }
    pub fn count(self: *const World) u32 {
        return self.live;
    }
    pub fn step(self: *World, dt: f32) void {
        for (self.slots.items) |*s| if (s.entity) |*e| {
            e.x += e.vx * dt;
            e.y += e.vy * dt;
        };
    }
};

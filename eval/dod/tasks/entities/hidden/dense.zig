const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Entity = struct { x: f32, y: f32, vx: f32, vy: f32, hp: u32, team: u8, name: [15]u8 };
pub const Handle = struct { slot: u32, generation: u32 };
pub const World = struct {
    rows: std.MultiArrayList(Row) = .empty,
    slots: std.ArrayList(Slot) = .empty,
    first_free: u32 = none,
    const none = std.math.maxInt(u32);
    const Row = struct { x: f32, y: f32, vx: f32, vy: f32, rest: Rest, slot: u32 };
    const Rest = struct { hp: u32, team: u8, name: [15]u8 };
    /// `row` is the next free slot while the slot is free.
    const Slot = struct { row: u32, generation: u32 };
    pub const empty: World = .{};
    pub fn deinit(self: *World, gpa: Allocator) void {
        self.rows.deinit(gpa);
        self.slots.deinit(gpa);
    }
    pub fn add(self: *World, gpa: Allocator, e: Entity) Allocator.Error!Handle {
        try self.rows.ensureUnusedCapacity(gpa, 1);
        if (self.first_free == none) {
            try self.slots.append(gpa, .{ .row = none, .generation = 0 });
            self.first_free = @intCast(self.slots.items.len - 1);
        }
        const slot = self.first_free;
        const s = &self.slots.items[slot];
        self.first_free = s.row;
        s.row = @intCast(self.rows.len);
        self.rows.appendAssumeCapacity(.{ .x = e.x, .y = e.y, .vx = e.vx, .vy = e.vy, .rest = .{ .hp = e.hp, .team = e.team, .name = e.name }, .slot = slot });
        return .{ .slot = slot, .generation = s.generation };
    }
    /// The generation moves on at removal, so a match means the slot is live.
    fn find(self: *const World, h: Handle) ?u32 {
        const s = self.slots.items[h.slot];
        return if (s.generation == h.generation) s.row else null;
    }
    pub fn remove(self: *World, h: Handle) bool {
        const row = self.find(h) orelse return false;
        self.rows.swapRemove(row);
        if (row < self.rows.len) self.slots.items[self.rows.items(.slot)[row]].row = row;
        self.slots.items[h.slot] = .{ .row = self.first_free, .generation = h.generation + 1 };
        self.first_free = h.slot;
        return true;
    }
    pub fn get(self: *const World, h: Handle) ?Entity {
        const r = self.rows.get(self.find(h) orelse return null);
        return .{ .x = r.x, .y = r.y, .vx = r.vx, .vy = r.vy, .hp = r.rest.hp, .team = r.rest.team, .name = r.rest.name };
    }
    pub fn count(self: *const World) u32 {
        return @intCast(self.rows.len);
    }
    pub fn step(self: *World, dt: f32) void {
        const s = self.rows.slice();
        for (s.items(.x), s.items(.vx)) |*x, vx| x.* += vx * dt;
        for (s.items(.y), s.items(.vy)) |*y, vy| y.* += vy * dt;
    }
};

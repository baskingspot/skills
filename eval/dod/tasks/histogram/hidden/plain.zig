const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Vehicle = struct { id: u64, driver: ?u32, lat: f64, lon: f64, odometer_m: u64, speed: f32, heading: f32, battery_pct: u8, charging: bool, plate: [10]u8 };
pub const Fleet = struct {
    list: std.ArrayList(Vehicle) = .empty,
    pub const empty: Fleet = .{};
    pub fn deinit(self: *Fleet, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn add(self: *Fleet, gpa: Allocator, v: Vehicle) Allocator.Error!u32 {
        try self.list.append(gpa, v);
        return @intCast(self.list.items.len - 1);
    }
    pub fn get(self: *const Fleet, slot: u32) Vehicle {
        return self.list.items[slot];
    }
    pub fn setBattery(self: *Fleet, slot: u32, pct: u8) void {
        self.list.items[slot].battery_pct = pct;
    }
    pub fn countLow(self: *const Fleet, pct: u8) u32 {
        var n: u32 = 0;
        for (self.list.items) |*v| n += @intFromBool(!v.charging and v.battery_pct < pct);
        return n;
    }
};

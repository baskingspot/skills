const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Vehicle = struct { id: u64, driver: ?u32, lat: f64, lon: f64, odometer_m: u64, speed: f32, heading: f32, battery_pct: u8, charging: bool, plate: [10]u8 };
pub const View = struct { lat_min: f64, lat_max: f64, lon_min: f64, lon_max: f64 };
pub const Fleet = struct {
    list: std.MultiArrayList(Vehicle) = .empty,
    pub const empty: Fleet = .{};
    pub fn deinit(self: *Fleet, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn add(self: *Fleet, gpa: Allocator, v: Vehicle) Allocator.Error!u32 {
        try self.list.append(gpa, v);
        return @intCast(self.list.len - 1);
    }
    pub fn get(self: *const Fleet, slot: u32) Vehicle {
        return self.list.get(slot);
    }
    pub fn move(self: *Fleet, slot: u32, lat: f64, lon: f64) void {
        self.list.items(.lat)[slot] = lat;
        self.list.items(.lon)[slot] = lon;
    }
    pub fn countInView(self: *const Fleet, view: View) u32 {
        var n: u32 = 0;
        const s = self.list.slice();
        for (s.items(.lat), s.items(.lon), s.items(.charging)) |lat, lon, charging| {
            const in_lat = @intFromBool(lat >= view.lat_min) & @intFromBool(lat <= view.lat_max);
            const in_lon = @intFromBool(lon >= view.lon_min) & @intFromBool(lon <= view.lon_max);
            n += in_lat & in_lon & @intFromBool(!charging);
        }
        return n;
    }
};

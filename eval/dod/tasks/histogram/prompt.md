Implement `Fleet` in `src/root.zig`. It holds the latest report from every vehicle a dispatch service tracks.

```zig
pub const Vehicle = struct {
    id: u64,
    driver: ?u32,
    lat: f64,
    lon: f64,
    odometer_m: u64,
    speed: f32,
    heading: f32,
    battery_pct: u8,
    charging: bool,
    plate: [10]u8,
};

pub const Fleet = struct {
    pub const empty: Fleet;
    pub fn deinit(self: *Fleet, gpa: Allocator) void;
    /// Returns the vehicle's slot. Slots count up from 0.
    pub fn add(self: *Fleet, gpa: Allocator, vehicle: Vehicle) Allocator.Error!u32;
    pub fn get(self: *const Fleet, slot: u32) Vehicle;
    pub fn setBattery(self: *Fleet, slot: u32, pct: u8) void;
    /// How many vehicles are not charging and have battery_pct < pct.
    pub fn countLow(self: *const Fleet, pct: u8) u32;
};
```

The service holds about one million vehicles, added once at startup. `countLow` runs thousands of times a minute with different thresholds. `setBattery` runs on every report. `get` runs when an operator opens a vehicle, a few times a minute.

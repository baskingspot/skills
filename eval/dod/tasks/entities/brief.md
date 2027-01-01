Implement `World` in `src/root.zig`. It owns the moving things in a simulation.

```zig
pub const Entity = struct {
    x: f32,
    y: f32,
    vx: f32,
    vy: f32,
    hp: u32,
    team: u8,
    name: [15]u8,
};

/// Your choice of type. Callers copy it and hold it for as long as they like.
pub const Handle = ...;

pub const World = struct {
    pub const empty: World;
    pub fn deinit(self: *World, gpa: Allocator) void;
    pub fn add(self: *World, gpa: Allocator, entity: Entity) Allocator.Error!Handle;
    /// Returns false if the entity is already gone.
    pub fn remove(self: *World, handle: Handle) bool;
    /// Returns null if the entity is gone, no matter what was added since.
    pub fn get(self: *const World, handle: Handle) ?Entity;
    pub fn count(self: *const World) u32;
    /// Adds vx * dt to x and vy * dt to y on every entity.
    pub fn step(self: *World, dt: f32) void;
};
```

The simulation holds about 200,000 entities.

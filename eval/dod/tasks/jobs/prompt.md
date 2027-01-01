Implement `Jobs` in `src/root.zig`. It tracks every job a scheduler knows about and advances the running ones.

```zig
pub const Job = struct {
    remaining: u32,
    owner: u32,
    created_at: u64,
    deadline: u64,
    cost: u64,
};

pub const Jobs = struct {
    pub const empty: Jobs;
    pub fn deinit(self: *Jobs, gpa: Allocator) void;
    /// Adds a paused job and returns its id. Ids count up from 0. `remaining` is at least 1.
    pub fn add(self: *Jobs, gpa: Allocator, job: Job) Allocator.Error!u32;
    /// The job, with its current `remaining`.
    pub fn get(self: *const Jobs, id: u32) Job;
    pub fn isRunning(self: *const Jobs, id: u32) bool;
    /// Starts a paused job. Does nothing if it is running or has finished.
    pub fn start(self: *Jobs, gpa: Allocator, id: u32) Allocator.Error!void;
    /// Pauses a running job. Does nothing if it is not running.
    pub fn pause(self: *Jobs, id: u32) void;
    /// Subtracts 1 from `remaining` on every running job. A job that reaches 0
    /// has finished and stops running. Returns how many finished.
    pub fn tick(self: *Jobs) u32;
};
```

The scheduler knows about 200,000 jobs. About 15% are running at any moment, scattered across the ids. `tick` runs 1,000 times a second. `start` and `pause` run a few dozen times between ticks. `get` is rare.

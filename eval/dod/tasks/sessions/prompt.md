Implement `Sessions` in `src/root.zig`. It is the session table of a proxy.

```zig
pub const Session = struct {
    key: u64,
    bytes_in: u64,
    bytes_out: u64,
    user: u32,
    expires_at: u32,
    region: u16,
    state: u8,
    secure: bool,
};

pub const Sessions = struct {
    pub const empty: Sessions;
    pub fn deinit(self: *Sessions, gpa: Allocator) void;
    /// Returns the session's slot. Slots count up from 0.
    pub fn add(self: *Sessions, gpa: Allocator, session: Session) Allocator.Error!u32;
    pub fn get(self: *const Sessions, slot: u32) Session;
    /// Adds to the session's byte counters and returns the updated session.
    pub fn record(self: *Sessions, slot: u32, bytes_in: u32, bytes_out: u32) Session;
};
```

The table holds about two million sessions. Each packet carries its slot, and packets arrive for sessions in no particular order. The proxy calls `record` once per packet, several million times a second, and uses every field of the result to route it. Nothing walks the whole table.

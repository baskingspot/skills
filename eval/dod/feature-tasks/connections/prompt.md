`src/root.zig` holds `Connections`, the client connections of one server process. When a connection fails we want to keep the reason, so the admin page can show it. Add these to `Connections`:

```zig
/// Closes the connection and records why. `reason` is at most 200 bytes and is
/// copied. Failing a connection again replaces the reason.
pub fn fail(self: *Connections, gpa: Allocator, slot: u32, reason: []const u8) Allocator.Error!void;

/// Why the connection failed, or null if it did not. Valid until the next call
/// that changes `Connections`.
pub fn failure(self: *const Connections, slot: u32) ?[]const u8;
```

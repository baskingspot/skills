`src/root.zig` holds `Outbox`, the messages our relay still has to deliver. Messages that have expired should be dropped instead of sent. Add this to `Outbox`:

```zig
/// Removes every message that has expired at `now` and returns how many there
/// were. The rest stay in order.
pub fn expire(self: *Outbox, gpa: Allocator, now: u64) usize;
```

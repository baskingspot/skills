`src/root.zig` holds `Seats`, the seats of one concert hall. Some guests need help at their seat, such as a ramp or a hearing loop, and the ushers want to know. `Assistance` is already there. Add these to `Seats`:

```zig
/// Records what the guest in this seat needs, in place of anything recorded
/// before. Null clears it.
pub fn setAssistance(self: *Seats, gpa: Allocator, seat: u32, new: ?Assistance) Allocator.Error!void;

pub fn assistanceAt(self: *const Seats, seat: u32) ?Assistance;
```

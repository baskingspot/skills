`src/root.zig` holds `Calendar`, the bookings of one venue. Staff want to see when it is busiest. Add this:

```zig
pub const Peak = struct { minute: u32, count: u32 };

/// In `Calendar`: the minute with the most bookings under way, and how many.
/// The earliest such minute if there are several. Null without bookings.
pub fn busiest(self: *const Calendar, gpa: Allocator) Allocator.Error!?Peak;
```

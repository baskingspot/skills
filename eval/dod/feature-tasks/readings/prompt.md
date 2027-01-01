`src/root.zig` holds `Readings`, what one sensor measured. When a value looks odd, an engineer wants to write down why. Add these to `Readings`:

```zig
/// Attaches a copy of `text` to the reading, in place of any earlier note.
pub fn annotate(self: *Readings, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void;

/// The reading's note, or null if it has none. Valid until the next change.
pub fn note(self: *const Readings, index: u32) ?[]const u8;
```

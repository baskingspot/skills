`src/root.zig` holds `Words`, the words of one document. The spelling checker wants to remember what the writer should have typed. Add these to `Words`:

```zig
/// Records a copy of the right spelling, in place of any earlier one.
pub fn correct(self: *Words, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void;

/// The right spelling, or null if none was recorded. Valid until the next change.
pub fn correction(self: *const Words, index: u32) ?[]const u8;
```

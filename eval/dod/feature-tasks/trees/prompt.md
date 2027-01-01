`src/root.zig` holds `Trees`, the trees a city looks after. When someone calls in about a broken branch, the gardeners want to keep what they said. Add these to `Trees`:

```zig
/// Records a copy of the report, in place of any earlier one for this tree.
pub fn reportDamage(self: *Trees, gpa: Allocator, tree: u32, text: []const u8) Allocator.Error!void;

/// What was reported, or null if nothing was. Valid until the next change.
pub fn damage(self: *const Trees, tree: u32) ?[]const u8;
```

`src/root.zig` holds `Snapshot`, the files of a project at one moment. Our watcher takes one before and after a build and needs to know what is different. Add this to `Snapshot`:

```zig
/// The paths in `self` that are not in `old` or have another hash there, in the
/// order they were added. The paths belong to `self`. The caller frees the slice.
pub fn changedSince(self: *const Snapshot, gpa: Allocator, old: *const Snapshot) Allocator.Error![]const []const u8;
```

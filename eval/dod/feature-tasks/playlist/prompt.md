`src/root.zig` holds `Playlist`, the tracks of one playlist in playing order. The web client lets people drag tracks around and then sends the ids in their new order. Add this to `Playlist`:

```zig
/// Puts the tracks in the order of `ids`, which names every track once.
pub fn arrange(self: *Playlist, gpa: Allocator, ids: []const u64) Allocator.Error!void;
```

`src/root.zig` holds `Terrain`, the ground of one game level. Players should be able to put up a sign on a cell. `Sign` is already there. Add these to `Terrain`:

```zig
/// Puts a sign on the cell, in place of any sign already there.
pub fn placeSign(self: *Terrain, gpa: Allocator, cell: u32, new: Sign) Allocator.Error!void;

pub fn signAt(self: *const Terrain, cell: u32) ?Sign;
```

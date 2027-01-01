`src/root.zig` holds `Catalog`, the products our shop sells. Wholesale customers send us an order as a list of lines, and we want to quote them a price. Add this to `Catalog`:

```zig
/// What the whole order costs, in cents. `error.UnknownSku` if a line names a
/// product we do not sell.
pub fn total(self: *const Catalog, gpa: Allocator, order: []const Line) error{ OutOfMemory, UnknownSku }!u64;
```

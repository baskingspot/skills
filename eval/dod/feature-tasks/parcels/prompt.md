`src/root.zig` holds `Parcels`, the parcels in one sorting centre. Now and then one comes from abroad and needs a customs declaration. `Customs` is already there. Add these to `Parcels`:

```zig
/// Records the declaration, in place of any earlier one.
pub fn declare(self: *Parcels, gpa: Allocator, parcel: u32, new: Customs) Allocator.Error!void;

pub fn declarationOf(self: *const Parcels, parcel: u32) ?Customs;
```

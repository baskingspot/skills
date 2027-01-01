`src/root.zig` holds `Accounts`, the accounts of one bank branch. Sometimes a court orders us to block an account, and we have to keep the details of the order. `Hold` is already there. Add these to `Accounts`:

```zig
/// Records the hold on an account, in place of any earlier one. Null lifts it.
pub fn setHold(self: *Accounts, gpa: Allocator, account: u32, new: ?Hold) Allocator.Error!void;

pub fn holdOn(self: *const Accounts, account: u32) ?Hold;
```

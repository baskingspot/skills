`src/root.zig` holds `Wallets`, what each customer has in their wallet. Customers can send each other money, and we settle the day's transfers every evening. Add this to `Wallets`:

```zig
/// Carries out every transfer. Both sides of each one have a wallet, and a
/// balance may go below zero. Changes nothing if it runs out of memory.
pub fn settle(self: *Wallets, gpa: Allocator, transfers: []const Transfer) Allocator.Error!void;
```

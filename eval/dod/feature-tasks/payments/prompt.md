`src/root.zig` holds `Payments`, the card payments a shop took. Once in a while a customer disputes one, and the shop has to keep their explanation. Add these to `Payments`:

```zig
/// Records a copy of the customer's explanation, in place of any earlier one.
pub fn dispute(self: *Payments, gpa: Allocator, payment: u32, text: []const u8) Allocator.Error!void;

/// The explanation, or null if the payment is not disputed. Valid until the
/// next change.
pub fn disputeOf(self: *const Payments, payment: u32) ?[]const u8;
```

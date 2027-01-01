`src/root.zig` knows the currencies our ticket machines take. The nightly report needs every payment in öre. Add this:

```zig
/// Each payment in öre, in the same order. `error.UnknownCurrency` if the
/// machines do not take one of them. The caller frees the result.
pub fn convert(gpa: Allocator, payments: []const Payment) error{ OutOfMemory, UnknownCurrency }![]u64;
```

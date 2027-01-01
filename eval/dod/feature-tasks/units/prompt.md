`src/root.zig` converts the weights people write in recipes. We want the weight of a whole recipe. Add this:

```zig
/// What all the amounts weigh together, in grams.
pub fn totalGrams(amounts: []const Amount) error{UnknownUnit}!u64;
```

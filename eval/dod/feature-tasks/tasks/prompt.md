`src/root.zig` holds `Plan`, the steps of a build and what each one waits for. We want to print the order the steps run in. Add this to `Plan`:

```zig
/// Every step, each after all the steps it needs. When several could come next,
/// the lowest id does. `error.Cycle` if there is no such order. Every id in
/// `needs` has been added by the time this is called. The caller frees the result.
pub fn order(self: *const Plan, gpa: Allocator) error{ OutOfMemory, Cycle }![]Id;
```

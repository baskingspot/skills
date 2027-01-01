`src/root.zig` holds `Staff`, everyone who works at one company. The directory page should show how many people report to each person. Add this to `Staff`:

```zig
/// How many people each person manages directly, in the order the people were
/// added. The caller frees the result.
pub fn reportCounts(self: *const Staff, gpa: Allocator) Allocator.Error![]u32;
```

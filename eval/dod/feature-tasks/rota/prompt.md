`src/root.zig` knows the shifts at a clinic. We want to print a rota for the notice board. Add this:

```zig
/// One line per entry, in order: the nurse, a space, the hours of the shift,
/// then `h` and a newline, as in `Kim 8h`. `error.UnknownShift` if there is no
/// such shift. The caller frees the result.
pub fn render(gpa: Allocator, rota: []const Entry) error{ OutOfMemory, UnknownShift }![]u8;
```

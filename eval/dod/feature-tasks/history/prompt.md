`src/root.zig` holds `Document`, the text of one file open in our editor. Add undo:

```zig
/// Reverts the most recent edit that is not yet undone. Returns false if there
/// is none.
pub fn undo(self: *Document, gpa: Allocator) Allocator.Error!bool;
```

Every `insert`, `replace`, and `delete` can be undone, back to the empty document. An edit after an undo goes on from there. There is no redo.

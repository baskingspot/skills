`src/root.zig` holds `Glossary`, how a translator renders the terms of one project. Before handing in a text, the translator wants to see which of its terms still need an entry. Add this to `Glossary`:

```zig
/// The terms that have no translation yet, in the order given. A term that is
/// given twice is listed twice. The strings are the caller's own. The caller
/// frees the slice.
pub fn untranslated(self: *const Glossary, gpa: Allocator, terms: []const []const u8) Allocator.Error![]const []const u8;
```

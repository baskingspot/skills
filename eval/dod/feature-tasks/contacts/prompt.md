`src/root.zig` holds `Book`, the address book of one account. Users want to import the contacts they exported from another app. Add this to `Book`:

```zig
/// Adds copies of `contacts`, in order, and returns how many were added. A
/// contact is skipped if its email is already in the book, including from
/// earlier in the same import.
pub fn import(self: *Book, gpa: Allocator, contacts: []const Contact) Allocator.Error!usize;
```

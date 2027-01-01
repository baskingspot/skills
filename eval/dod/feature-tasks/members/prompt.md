`src/root.zig` holds `Members`, the members of a climbing club. Some of them go by a nickname. Add these to `Members`:

```zig
/// Sets the member's nickname. Null removes it.
pub fn setNickname(self: *Members, gpa: Allocator, number: u32, nickname: ?[16]u8) Allocator.Error!void;

pub fn nicknameOf(self: *const Members, number: u32) ?[16]u8;
```

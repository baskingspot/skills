const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Session = struct { key: u64, bytes_in: u64, bytes_out: u64, user: u32, expires_at: u32, region: u16, state: u8, secure: bool };
/// The wrong answer on purpose. It shows what a needless conversion costs.
pub const Sessions = struct {
    list: std.MultiArrayList(Session) = .empty,
    pub const empty: Sessions = .{};
    pub fn deinit(self: *Sessions, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn add(self: *Sessions, gpa: Allocator, s: Session) Allocator.Error!u32 {
        try self.list.append(gpa, s);
        return @intCast(self.list.len - 1);
    }
    pub fn get(self: *const Sessions, slot: u32) Session {
        return self.list.get(slot);
    }
    pub fn record(self: *Sessions, slot: u32, in: u32, out: u32) Session {
        const s = self.list.slice();
        s.items(.bytes_in)[slot] +%= in;
        s.items(.bytes_out)[slot] +%= out;
        return s.get(slot);
    }
};

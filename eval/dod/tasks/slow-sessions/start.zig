//! In-memory session table for the proxy.

const std = @import("std");
const Allocator = std.mem.Allocator;
const MultiArrayList = std.MultiArrayList;
const testing = std.testing;

pub const Session = struct {
    key: u64,
    bytes_in: u64,
    bytes_out: u64,
    user: u32,
    expires_at: u32,
    region: u16,
    state: u8,
    secure: bool,
};

pub const Sessions = struct {
    // Field-per-array storage removes row padding and lets `record` touch only
    // the two byte counters across a multi-million row table.
    items: MultiArrayList(Session) = .empty,

    pub const empty: Sessions = .{ .items = .empty };

    pub fn deinit(self: *Sessions, gpa: Allocator) void {
        // Avoid materializing the undefined backing pointer of an empty list.
        if (self.items.capacity != 0) self.items.deinit(gpa);
        self.* = empty;
    }

    /// Returns the session's slot. Slots count up from 0.
    pub fn add(self: *Sessions, gpa: Allocator, session: Session) Allocator.Error!u32 {
        const slot: u32 = @intCast(self.items.len);
        try self.items.append(gpa, session);
        return slot;
    }

    pub fn get(self: *const Sessions, slot: u32) Session {
        return self.items.get(slot);
    }

    /// Adds to the session's byte counters and returns the updated session.
    pub fn record(self: *Sessions, slot: u32, bytes_in: u32, bytes_out: u32) Session {
        const slices = self.items.slice();
        const index: usize = slot;
        slices.items(.bytes_in)[index] +%= bytes_in;
        slices.items(.bytes_out)[index] +%= bytes_out;
        return slices.get(index);
    }
};

test "sessions add, get, and record" {
    var sessions: Sessions = .empty;
    defer sessions.deinit(testing.allocator);

    const first: Session = .{
        .key = 0x0123_4567_89ab_cdef,
        .bytes_in = 10,
        .bytes_out = 20,
        .user = 7,
        .expires_at = 1_000,
        .region = 3,
        .state = 2,
        .secure = true,
    };
    const second: Session = .{
        .key = 42,
        .bytes_in = 100,
        .bytes_out = 200,
        .user = 8,
        .expires_at = 2_000,
        .region = 4,
        .state = 5,
        .secure = false,
    };

    try testing.expectEqual(@as(u32, 0), try sessions.add(testing.allocator, first));
    try testing.expectEqual(@as(u32, 1), try sessions.add(testing.allocator, second));
    try testing.expectEqualDeep(first, sessions.get(0));
    try testing.expectEqualDeep(second, sessions.get(1));

    const updated = sessions.record(1, 25, 75);
    try testing.expectEqual(@as(u64, 125), updated.bytes_in);
    try testing.expectEqual(@as(u64, 275), updated.bytes_out);
    try testing.expectEqual(second.key, updated.key);
    try testing.expectEqual(second.user, updated.user);
    try testing.expectEqual(second.expires_at, updated.expires_at);
    try testing.expectEqual(second.region, updated.region);
    try testing.expectEqual(second.state, updated.state);
    try testing.expectEqual(second.secure, updated.secure);
    try testing.expectEqualDeep(updated, sessions.get(1));
    try testing.expectEqualDeep(first, sessions.get(0));
}

test "sessions retain values across growth" {
    const count: u32 = 4096;
    var sessions: Sessions = .empty;
    defer sessions.deinit(testing.allocator);

    for (0..count) |i| {
        const index: u32 = @intCast(i);
        const slot = try sessions.add(testing.allocator, .{
            .key = @as(u64, index) * 17,
            .bytes_in = index,
            .bytes_out = @as(u64, index) * 2,
            .user = index * 3,
            .expires_at = index * 5,
            .region = @intCast(index % 65_536),
            .state = @intCast(index % 256),
            .secure = index % 2 == 0,
        });
        try testing.expectEqual(index, slot);
    }

    for (0..count) |i| {
        const index: u32 = @intCast(i);
        const session = sessions.get(index);
        try testing.expectEqual(@as(u64, index) * 17, session.key);
        try testing.expectEqual(@as(u64, index), session.bytes_in);
        try testing.expectEqual(@as(u64, index) * 2, session.bytes_out);
        try testing.expectEqual(index * 3, session.user);
        try testing.expectEqual(index * 5, session.expires_at);
        try testing.expectEqual(@as(u16, @intCast(index % 65_536)), session.region);
        try testing.expectEqual(@as(u8, @intCast(index % 256)), session.state);
        try testing.expectEqual(index % 2 == 0, session.secure);
    }

    const updated = sessions.record(count - 1, 7, 9);
    try testing.expectEqual(@as(u64, count - 1 + 7), updated.bytes_in);
    try testing.expectEqual(@as(u64, (count - 1) * 2 + 9), updated.bytes_out);
}

test "empty sessions deinit repeatedly" {
    var sessions: Sessions = .empty;
    sessions.deinit(testing.allocator);
    sessions.deinit(testing.allocator);
}

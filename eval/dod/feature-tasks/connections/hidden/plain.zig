//! The client connections of one server process.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Connection = struct {
    id: u64,
    peer: u32,
    /// Seconds since the epoch.
    last_seen: u64,
    open: bool,
    reason: [200]u8 = undefined,
    reason_len: ?u8 = null,
};

pub const Connections = struct {
    list: std.ArrayList(Connection),

    pub const empty: Connections = .{ .list = .empty };

    pub fn deinit(self: *Connections, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the connection's slot. Slots count up from 0.
    pub fn add(self: *Connections, gpa: Allocator, id: u64, peer: u32, now: u64) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .id = id, .peer = peer, .last_seen = now, .open = true });
        return @intCast(self.list.items.len - 1);
    }

    pub fn touch(self: *Connections, slot: u32, now: u64) void {
        self.list.items[slot].last_seen = now;
    }

    pub fn isOpen(self: *const Connections, slot: u32) bool {
        return self.list.items[slot].open;
    }

    /// How many open connections were last seen before `before`. The event loop
    /// uses it to size its next sweep.
    pub fn countIdle(self: *const Connections, before: u64) usize {
        var n: usize = 0;
        for (self.list.items) |*connection| {
            if (connection.open and connection.last_seen < before) n += 1;
        }
        return n;
    }

    pub fn close(self: *Connections, slot: u32) void {
        self.list.items[slot].open = false;
    }

    pub fn fail(self: *Connections, _: Allocator, slot: u32, reason: []const u8) Allocator.Error!void {
        const connection = &self.list.items[slot];
        connection.open = false;
        connection.reason_len = @intCast(reason.len);
        @memcpy(connection.reason[0..reason.len], reason);
    }
    pub fn failure(self: *const Connections, slot: u32) ?[]const u8 {
        const connection = &self.list.items[slot];
        return if (connection.reason_len) |n| connection.reason[0..n] else null;
    }
};

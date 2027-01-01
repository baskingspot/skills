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
};

pub const Connections = struct {
    list: std.ArrayList(Connection),
    failures: std.array_hash_map.Auto(u32, []u8) = .empty,

    pub const empty: Connections = .{ .list = .empty };

    pub fn deinit(self: *Connections, gpa: Allocator) void {
        self.list.deinit(gpa);
        for (self.failures.values()) |text| gpa.free(text);
        self.failures.deinit(gpa);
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

    pub fn fail(self: *Connections, gpa: Allocator, slot: u32, reason: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, reason);
        errdefer gpa.free(copy);
        const entry = try self.failures.getOrPut(gpa, slot);
        if (entry.found_existing) gpa.free(entry.value_ptr.*);
        entry.value_ptr.* = copy;
        self.list.items[slot].open = false;
    }
    pub fn failure(self: *const Connections, slot: u32) ?[]const u8 {
        return self.failures.get(slot);
    }
};

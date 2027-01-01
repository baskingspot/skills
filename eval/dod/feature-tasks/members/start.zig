//! The members of a climbing club, by membership number.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Member = struct {
    name: [32]u8,
    joined: u32,
};

pub const Members = struct {
    list: std.ArrayList(Member),

    pub const empty: Members = .{ .list = .empty };

    pub fn deinit(self: *Members, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the membership number, which counts up from 0.
    pub fn add(self: *Members, gpa: Allocator, name: [32]u8, joined: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .name = name, .joined = joined });
        return @intCast(self.list.items.len - 1);
    }

    /// Called at the front desk when someone shows their card.
    pub fn get(self: *const Members, number: u32) Member {
        return self.list.items[number];
    }
};

test "finds a member by number" {
    var members: Members = .empty;
    defer members.deinit(testing.allocator);
    const number = try members.add(testing.allocator, @splat('a'), 2020);
    try testing.expectEqual(2020, members.get(number).joined);
}

//! The members of a climbing club, by membership number.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Member = struct {
    name: [32]u8,
    joined: u32,
    nickname: ?[16]u8 = null,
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

    pub fn setNickname(self: *Members, _: Allocator, number: u32, nickname: ?[16]u8) Allocator.Error!void {
        self.list.items[number].nickname = nickname;
    }
    pub fn nicknameOf(self: *const Members, number: u32) ?[16]u8 {
        return self.list.items[number].nickname;
    }
};

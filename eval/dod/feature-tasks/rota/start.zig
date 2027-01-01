//! Who works which shift at a clinic.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Shift = struct {
    name: []const u8,
    hours: u8,
};

/// The day is always split like this.
pub const shifts = [_]Shift{
    .{ .name = "early", .hours = 8 },
    .{ .name = "late", .hours = 7 },
    .{ .name = "night", .hours = 10 },
};

pub const Entry = struct {
    nurse: []const u8,
    shift: []const u8,
};

pub fn hoursIn(shift: []const u8) ?u8 {
    for (shifts) |known| {
        if (mem.eql(u8, known.name, shift)) return known.hours;
    }
    return null;
}

test "knows the shifts" {
    try testing.expectEqual(10, hoursIn("night"));
    try testing.expectEqual(null, hoursIn("lunch"));
}

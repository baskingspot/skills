//! Who works which shift at a clinic.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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

pub fn render(gpa: Allocator, rota: []const Entry) error{ OutOfMemory, UnknownShift }![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    for (rota) |entry| try out.print(gpa, "{s} {d}h\n", .{ entry.nurse, hoursIn(entry.shift) orelse return error.UnknownShift });
    return out.toOwnedSlice(gpa);
}

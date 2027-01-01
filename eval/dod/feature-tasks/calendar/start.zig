//! The bookings of one venue.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

/// Minutes since the venue opened. `end` is after `start` and is not included.
pub const Booking = struct {
    start: u32,
    end: u32,
    party: u32,
};

pub const Calendar = struct {
    /// In the order they were made.
    bookings: std.ArrayList(Booking),

    pub const empty: Calendar = .{ .bookings = .empty };

    pub fn deinit(self: *Calendar, gpa: Allocator) void {
        self.bookings.deinit(gpa);
        self.* = undefined;
    }

    pub fn add(self: *Calendar, gpa: Allocator, booking: Booking) Allocator.Error!void {
        try self.bookings.append(gpa, booking);
    }

    /// How many bookings are under way at `minute`.
    pub fn activeAt(self: *const Calendar, minute: u32) u32 {
        var n: u32 = 0;
        for (self.bookings.items) |booking| {
            if (booking.start <= minute and minute < booking.end) n += 1;
        }
        return n;
    }
};

test "counts active bookings" {
    var calendar: Calendar = .empty;
    defer calendar.deinit(testing.allocator);
    try calendar.add(testing.allocator, .{ .start = 10, .end = 20, .party = 2 });
    try calendar.add(testing.allocator, .{ .start = 15, .end = 30, .party = 4 });
    try testing.expectEqual(1, calendar.activeAt(10));
    try testing.expectEqual(2, calendar.activeAt(15));
    try testing.expectEqual(1, calendar.activeAt(20));
}

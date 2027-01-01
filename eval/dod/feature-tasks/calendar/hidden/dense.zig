//! The bookings of one venue.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

/// Minutes since the venue opened. `end` is after `start` and is not included.
pub const Booking = struct {
    start: u32,
    end: u32,
    party: u32,
};

pub const Peak = struct { minute: u32, count: u32 };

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

    pub fn busiest(self: *const Calendar, gpa: Allocator) Allocator.Error!?Peak {
        const n = self.bookings.items.len;
        if (n == 0) return null;
        const times = try gpa.alloc(u32, n * 2);
        defer gpa.free(times);
        const starts = times[0..n];
        const ends = times[n..];
        for (self.bookings.items, starts, ends) |booking, *s, *e| {
            s.* = booking.start;
            e.* = booking.end;
        }
        mem.sortUnstable(u32, starts, {}, std.sort.asc(u32));
        mem.sortUnstable(u32, ends, {}, std.sort.asc(u32));
        var peak: Peak = .{ .minute = 0, .count = 0 };
        var ended: usize = 0;
        for (starts, 1..) |minute, begun| {
            while (ends[ended] <= minute) ended += 1;
            const count: u32 = @intCast(begun - ended);
            if (count > peak.count) peak = .{ .minute = minute, .count = count };
        }
        return peak;
    }
};

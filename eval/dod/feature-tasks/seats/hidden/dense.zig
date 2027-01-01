//! The seats of one concert hall.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Seat = struct {
    row: u32,
    price_cents: u32,
};

/// What a guest needs at their seat.
pub const Assistance = struct {
    guest: u64,
    companion: ?u64,
    arrives_at: u32,
    equipment: [32]u8,
};

pub const Seats = struct {
    list: std.ArrayList(Seat),
    assistance: std.array_hash_map.Auto(u32, Assistance) = .empty,

    pub const empty: Seats = .{ .list = .empty };

    pub fn deinit(self: *Seats, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.assistance.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Seats, gpa: Allocator, row: u32, price_cents: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .row = row, .price_cents = price_cents });
        return @intCast(self.list.items.len - 1);
    }

    /// How many seats cost at most `cents`. The booking page shows it while
    /// people move the price slider.
    pub fn countUpTo(self: *const Seats, cents: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*row| {
            if (row.price_cents <= cents) n += 1;
        }
        return n;
    }

    pub fn setAssistance(self: *Seats, gpa: Allocator, seat: u32, new: ?Assistance) Allocator.Error!void {
        if (new) |x| try self.assistance.put(gpa, seat, x) else _ = self.assistance.swapRemove(seat);
    }
    pub fn assistanceAt(self: *const Seats, seat: u32) ?Assistance {
        return self.assistance.get(seat);
    }
};

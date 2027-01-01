//! The parcels in one sorting centre.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Parcel = struct {
    grams: u32,
    zone: u32,
};

/// What customs needs to know about a parcel from abroad.
pub const Customs = struct {
    contents: [48]u8,
    value_cents: u64,
    country: [2]u8,
};

pub const Parcels = struct {
    list: std.ArrayList(Slot),
    const Slot = struct { row: Parcel, extra: ?Customs = null };

    pub const empty: Parcels = .{ .list = .empty };

    pub fn deinit(self: *Parcels, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Parcels, gpa: Allocator, grams: u32, zone: u32) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .row = .{ .grams = grams, .zone = zone } });
        return @intCast(self.list.items.len - 1);
    }

    /// How many parcels weigh more than `grams`. The belt controller asks for it
    /// all the time.
    pub fn countHeavier(self: *const Parcels, grams: u32) u32 {
        var n: u32 = 0;
        for (self.list.items) |*slot| {
            const row = &slot.row;
            if (row.grams > grams) n += 1;
        }
        return n;
    }

    pub fn declare(self: *Parcels, _: Allocator, parcel: u32, new: Customs) Allocator.Error!void {
        self.list.items[parcel].extra = new;
    }
    pub fn declarationOf(self: *const Parcels, parcel: u32) ?Customs {
        return self.list.items[parcel].extra;
    }
};

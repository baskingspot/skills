//! The words of one document, in reading order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Word = struct {
    start: u32,
    len: u16,
    known: bool,
};

pub const Words = struct {
    list: std.ArrayList(Slot),
    const Slot = struct { row: Word, extra: ?[]u8 = null };

    pub const empty: Words = .{ .list = .empty };

    pub fn deinit(self: *Words, gpa: Allocator) void {
        for (self.list.items) |slot| if (slot.extra) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Words, gpa: Allocator, start: u32, len: u16, known: bool) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .row = .{ .start = start, .len = len, .known = known } });
        return @intCast(self.list.items.len - 1);
    }

    /// How many words of at least `min_len` letters are not in the dictionary.
    /// The status bar shows it while you type.
    pub fn countUnknown(self: *const Words, min_len: u16) u32 {
        var n: u32 = 0;
        for (self.list.items) |*slot| {
            const row = &slot.row;
            if (!row.known and row.len >= min_len) n += 1;
        }
        return n;
    }

    pub fn correct(self: *Words, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        const slot = &self.list.items[index];
        if (slot.extra) |old| gpa.free(old);
        slot.extra = copy;
    }
    pub fn correction(self: *const Words, index: u32) ?[]const u8 {
        return self.list.items[index].extra;
    }
};

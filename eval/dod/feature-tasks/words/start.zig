//! The words of one document, in reading order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Word = struct {
    start: u32,
    len: u16,
    known: bool,
};

pub const Words = struct {
    list: std.ArrayList(Word),

    pub const empty: Words = .{ .list = .empty };

    pub fn deinit(self: *Words, gpa: Allocator) void {
        self.list.deinit(gpa);
        self.* = undefined;
    }

    /// Returns the index, which counts up from 0.
    pub fn add(self: *Words, gpa: Allocator, start: u32, len: u16, known: bool) Allocator.Error!u32 {
        try self.list.append(gpa, .{ .start = start, .len = len, .known = known });
        return @intCast(self.list.items.len - 1);
    }

    /// How many words of at least `min_len` letters are not in the dictionary.
    /// The status bar shows it while you type.
    pub fn countUnknown(self: *const Words, min_len: u16) u32 {
        var n: u32 = 0;
        for (self.list.items) |*row| {
            if (!row.known and row.len >= min_len) n += 1;
        }
        return n;
    }
};

test "counts unknown words" {
    var words: Words = .empty;
    defer words.deinit(testing.allocator);
    _ = try words.add(testing.allocator, 0, 5, true);
    _ = try words.add(testing.allocator, 6, 4, false);
    try testing.expectEqual(1, words.countUnknown(1));
}

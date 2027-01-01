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
    list: std.ArrayList(Word),
    notes: std.array_hash_map.Auto(u32, []u8) = .empty,

    pub const empty: Words = .{ .list = .empty };

    pub fn deinit(self: *Words, gpa: Allocator) void {
        for (self.notes.values()) |text| gpa.free(text);
        self.list.deinit(gpa);
        self.notes.deinit(gpa);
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

    pub fn correct(self: *Words, gpa: Allocator, index: u32, text: []const u8) Allocator.Error!void {
        const copy = try gpa.dupe(u8, text);
        errdefer gpa.free(copy);
        const entry = try self.notes.getOrPut(gpa, index);
        if (entry.found_existing) gpa.free(entry.value_ptr.*);
        entry.value_ptr.* = copy;
    }
    pub fn correction(self: *const Words, index: u32) ?[]const u8 {
        return self.notes.get(index);
    }
};

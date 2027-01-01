//! The tracks of one playlist, in playing order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Track = struct {
    id: u64,
    seconds: u16,
    plays: u32,
};

pub const Playlist = struct {
    tracks: std.ArrayList(Track),

    pub const empty: Playlist = .{ .tracks = .empty };

    pub fn deinit(self: *Playlist, gpa: Allocator) void {
        self.tracks.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a track at the end. Every id is added once.
    pub fn add(self: *Playlist, gpa: Allocator, track: Track) Allocator.Error!void {
        try self.tracks.append(gpa, track);
    }

    pub fn len(self: *const Playlist) usize {
        return self.tracks.items.len;
    }

    pub fn at(self: *const Playlist, index: usize) Track {
        return self.tracks.items[index];
    }

    pub fn indexOf(self: *const Playlist, id: u64) ?usize {
        for (self.tracks.items, 0..) |track, i| {
            if (track.id == id) return i;
        }
        return null;
    }
};

test "keeps playing order" {
    var playlist: Playlist = .empty;
    defer playlist.deinit(testing.allocator);
    try playlist.add(testing.allocator, .{ .id = 9, .seconds = 200, .plays = 0 });
    try playlist.add(testing.allocator, .{ .id = 4, .seconds = 180, .plays = 3 });
    try testing.expectEqual(4, playlist.at(1).id);
    try testing.expectEqual(0, playlist.indexOf(9));
}

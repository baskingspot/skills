//! The tracks of one playlist, in playing order.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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

    pub fn arrange(self: *Playlist, gpa: Allocator, ids: []const u64) Allocator.Error!void {
        const old = try gpa.dupe(Track, self.tracks.items);
        defer gpa.free(old);
        var index: std.AutoHashMapUnmanaged(u64, u32) = .empty;
        defer index.deinit(gpa);
        try index.ensureTotalCapacity(gpa, @intCast(old.len));
        for (old, 0..) |track, i| index.putAssumeCapacity(track.id, @intCast(i));
        for (ids, self.tracks.items) |id, *track| track.* = old[index.get(id).?];
    }
};

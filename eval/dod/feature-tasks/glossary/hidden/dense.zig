//! How a translator renders the terms of one project.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Entry = struct {
    term: []const u8,
    translation: []const u8,
};

/// Owns a copy of every string.
pub const Glossary = struct {
    entries: std.ArrayList(Entry),

    pub const empty: Glossary = .{ .entries = .empty };

    pub fn deinit(self: *Glossary, gpa: Allocator) void {
        for (self.entries.items) |entry| {
            gpa.free(entry.term);
            gpa.free(entry.translation);
        }
        self.entries.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a term. Every term is added once.
    pub fn add(self: *Glossary, gpa: Allocator, term: []const u8, translation: []const u8) Allocator.Error!void {
        try self.entries.ensureUnusedCapacity(gpa, 1);
        const own_term = try gpa.dupe(u8, term);
        errdefer gpa.free(own_term);
        self.entries.appendAssumeCapacity(.{ .term = own_term, .translation = try gpa.dupe(u8, translation) });
    }

    pub fn translate(self: *const Glossary, term: []const u8) ?[]const u8 {
        for (self.entries.items) |entry| {
            if (mem.eql(u8, entry.term, term)) return entry.translation;
        }
        return null;
    }

    pub fn untranslated(self: *const Glossary, gpa: Allocator, terms: []const []const u8) Allocator.Error![]const []const u8 {
        var known: std.StringHashMapUnmanaged(void) = .empty;
        defer known.deinit(gpa);
        try known.ensureTotalCapacity(gpa, @intCast(self.entries.items.len));
        for (self.entries.items) |entry| known.putAssumeCapacity(entry.term, {});
        var out: std.ArrayList([]const u8) = .empty;
        errdefer out.deinit(gpa);
        for (terms) |term| if (!known.contains(term)) try out.append(gpa, term);
        return out.toOwnedSlice(gpa);
    }
};

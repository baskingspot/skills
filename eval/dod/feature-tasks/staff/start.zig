//! Everyone who works at one company.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Person = struct {
    badge: u64,
    /// The badge of their manager, who is always in the same `Staff`.
    manager: ?u64,
    started: u16,
};

pub const Staff = struct {
    people: std.ArrayList(Person),

    pub const empty: Staff = .{ .people = .empty };

    pub fn deinit(self: *Staff, gpa: Allocator) void {
        self.people.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a person. Every badge is added once.
    pub fn add(self: *Staff, gpa: Allocator, person: Person) Allocator.Error!void {
        try self.people.append(gpa, person);
    }

    /// Where the person with this badge is in the order they were added.
    pub fn indexOf(self: *const Staff, badge: u64) ?usize {
        for (self.people.items, 0..) |person, i| {
            if (person.badge == badge) return i;
        }
        return null;
    }
};

test "finds people by badge" {
    var staff: Staff = .empty;
    defer staff.deinit(testing.allocator);
    try staff.add(testing.allocator, .{ .badge = 70, .manager = null, .started = 2001 });
    try staff.add(testing.allocator, .{ .badge = 12, .manager = 70, .started = 2010 });
    try testing.expectEqual(1, staff.indexOf(12));
    try testing.expectEqual(null, staff.indexOf(13));
}

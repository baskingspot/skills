//! Everyone who works at one company.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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

    pub fn reportCounts(self: *const Staff, gpa: Allocator) Allocator.Error![]u32 {
        const counts = try gpa.alloc(u32, self.people.items.len);
        errdefer gpa.free(counts);
        @memset(counts, 0);
        var index: std.AutoHashMapUnmanaged(u64, u32) = .empty;
        defer index.deinit(gpa);
        try index.ensureTotalCapacity(gpa, @intCast(counts.len));
        for (self.people.items, 0..) |person, i| index.putAssumeCapacity(person.badge, @intCast(i));
        for (self.people.items) |person| if (person.manager) |badge| {
            counts[index.get(badge).?] += 1;
        };
        return counts;
    }
};

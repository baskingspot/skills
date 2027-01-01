//! Messages waiting to be delivered, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Message = struct {
    id: u64,
    recipient: u32,
    /// Seconds since the epoch. The message is worthless at and after this time.
    expires_at: u64,
    body: []const u8,
};

/// Owns a copy of every body.
pub const Outbox = struct {
    messages: std.ArrayList(Message),

    pub const empty: Outbox = .{ .messages = .empty };

    pub fn deinit(self: *Outbox, gpa: Allocator) void {
        for (self.messages.items) |message| gpa.free(message.body);
        self.messages.deinit(gpa);
        self.* = undefined;
    }

    pub fn push(self: *Outbox, gpa: Allocator, message: Message) Allocator.Error!void {
        try self.messages.ensureUnusedCapacity(gpa, 1);
        var copy = message;
        copy.body = try gpa.dupe(u8, message.body);
        self.messages.appendAssumeCapacity(copy);
    }

    /// The waiting messages, oldest first.
    pub fn pending(self: *const Outbox) []const Message {
        return self.messages.items;
    }

    /// Removes the message at `index` once it is delivered.
    pub fn remove(self: *Outbox, gpa: Allocator, index: usize) void {
        gpa.free(self.messages.orderedRemove(index).body);
    }
};

test "keeps messages in order" {
    var outbox: Outbox = .empty;
    defer outbox.deinit(testing.allocator);
    for (0..3) |i| try outbox.push(testing.allocator, .{ .id = i, .recipient = 9, .expires_at = 100, .body = "hi" });
    outbox.remove(testing.allocator, 1);
    try testing.expectEqual(2, outbox.pending().len);
    try testing.expectEqual(0, outbox.pending()[0].id);
    try testing.expectEqual(2, outbox.pending()[1].id);
}

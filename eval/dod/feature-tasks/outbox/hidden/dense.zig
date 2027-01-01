//! Messages waiting to be delivered, oldest first.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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

    pub fn expire(self: *Outbox, gpa: Allocator, now: u64) usize {
        var kept: usize = 0;
        for (self.messages.items) |message| {
            if (message.expires_at <= now) {
                gpa.free(message.body);
            } else {
                self.messages.items[kept] = message;
                kept += 1;
            }
        }
        const n = self.messages.items.len - kept;
        self.messages.shrinkRetainingCapacity(kept);
        return n;
    }
};

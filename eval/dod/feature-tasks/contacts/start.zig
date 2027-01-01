//! The address book of one account.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Contact = struct {
    name: []const u8,
    email: []const u8,
    phone: []const u8,
};

/// Owns a copy of every string. Emails are unique, ignoring ASCII case.
pub const Book = struct {
    contacts: std.ArrayList(Contact),

    pub const empty: Book = .{ .contacts = .empty };

    pub fn deinit(self: *Book, gpa: Allocator) void {
        for (self.contacts.items) |contact| free(gpa, contact);
        self.contacts.deinit(gpa);
        self.* = undefined;
    }

    fn free(gpa: Allocator, contact: Contact) void {
        gpa.free(contact.name);
        gpa.free(contact.email);
        gpa.free(contact.phone);
    }

    fn copy(gpa: Allocator, contact: Contact) Allocator.Error!Contact {
        const name = try gpa.dupe(u8, contact.name);
        errdefer gpa.free(name);
        const email = try gpa.dupe(u8, contact.email);
        errdefer gpa.free(email);
        return .{ .name = name, .email = email, .phone = try gpa.dupe(u8, contact.phone) };
    }

    /// The contact with this email, ignoring ASCII case.
    pub fn find(self: *const Book, email: []const u8) ?*const Contact {
        for (self.contacts.items) |*contact| {
            if (std.ascii.eqlIgnoreCase(contact.email, email)) return contact;
        }
        return null;
    }

    pub fn add(self: *Book, gpa: Allocator, contact: Contact) error{ OutOfMemory, DuplicateEmail }!void {
        if (self.find(contact.email) != null) return error.DuplicateEmail;
        try self.contacts.ensureUnusedCapacity(gpa, 1);
        self.contacts.appendAssumeCapacity(try copy(gpa, contact));
    }
};

test "emails are unique" {
    var book: Book = .empty;
    defer book.deinit(testing.allocator);
    try book.add(testing.allocator, .{ .name = "Ann", .email = "ann@example.com", .phone = "1" });
    try testing.expectError(error.DuplicateEmail, book.add(testing.allocator, .{ .name = "A", .email = "ANN@example.com", .phone = "2" }));
    try testing.expectEqualStrings("Ann", book.find("Ann@Example.com").?.name);
    try testing.expectEqual(null, book.find("bob@example.com"));
}

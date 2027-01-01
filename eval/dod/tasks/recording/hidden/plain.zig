//! The drawing commands of one document, in the order they were issued.

const std = @import("std");
const Allocator = std.mem.Allocator;
const testing = std.testing;

pub const Point = struct { x: f32, y: f32 };
pub const Rect = struct { x: f32, y: f32, w: f32, h: f32 };

pub const Image = struct {
    id: u32,
    source: Rect,
    target: Rect,
    opacity: f32,
    tint: ?u32,
    /// Alternative text. May be empty.
    label: []const u8,
};

/// In a typical document about half the commands are `line_to`, a third
/// `move_to`, and the rest mostly `color` and `fill`. About 2% are `image`.
pub const Command = union(enum) {
    move_to: Point,
    line_to: Point,
    color: u32,
    fill,
    image: Image,
};

pub const Recording = struct {
    commands: std.ArrayList(*Entry),

    const Entry = struct {
        command: Command,
        index: usize,
        is_drawing: bool,
    };

    pub const empty: Recording = .{ .commands = .empty };

    pub fn deinit(self: *Recording, gpa: Allocator) void {
        for (self.commands.items) |entry| {
            switch (entry.command) {
                .image => |image| gpa.free(image.label),
                else => {},
            }
            gpa.destroy(entry);
        }
        self.commands.deinit(gpa);
        self.* = undefined;
    }

    /// Copies the command, including an image's label.
    pub fn append(self: *Recording, gpa: Allocator, command: Command) Allocator.Error!void {
        const entry = try gpa.create(Entry);
        errdefer gpa.destroy(entry);
        entry.* = .{
            .command = command,
            .index = self.commands.items.len,
            .is_drawing = switch (command) {
                .line_to, .fill, .image => true,
                .move_to, .color => false,
            },
        };
        switch (entry.command) {
            .image => |*image| image.label = try gpa.dupe(u8, image.label),
            else => {},
        }
        errdefer switch (entry.command) {
            .image => |image| gpa.free(image.label),
            else => {},
        };
        try self.commands.append(gpa, entry);
    }

    pub fn len(self: *const Recording) usize {
        return self.commands.items.len;
    }

    /// The command at `index`. A label is valid until the next `append` or `deinit`.
    pub fn get(self: *const Recording, index: usize) Command {
        return self.commands.items[index].command;
    }

    /// How many commands put something on the canvas.
    pub fn drawingCount(self: *const Recording) usize {
        var n: usize = 0;
        for (self.commands.items) |entry| {
            if (entry.is_drawing) n += 1;
        }
        return n;
    }

    /// Changes the color of the command at `index`, which must be a `color`.
    pub fn setColor(self: *Recording, index: usize, rgba: u32) void {
        self.commands.items[index].command.color = rgba;
    }
};

test "records and plays back" {
    var recording: Recording = .empty;
    defer recording.deinit(testing.allocator);
    try recording.append(testing.allocator, .{ .move_to = .{ .x = 1, .y = 2 } });
    try recording.append(testing.allocator, .{ .color = 0xff00ffff });
    try recording.append(testing.allocator, .{ .image = .{
        .id = 7,
        .source = .{ .x = 0, .y = 0, .w = 16, .h = 16 },
        .target = .{ .x = 5, .y = 5, .w = 32, .h = 32 },
        .opacity = 0.5,
        .tint = null,
        .label = "logo",
    } });
    try recording.append(testing.allocator, .fill);

    try testing.expectEqual(4, recording.len());
    try testing.expectEqual(2, recording.drawingCount());
    try testing.expectEqual(1, recording.get(0).move_to.x);
    try testing.expectEqualStrings("logo", recording.get(2).image.label);
    recording.setColor(1, 0x000000ff);
    try testing.expectEqual(0x000000ff, recording.get(1).color);
}

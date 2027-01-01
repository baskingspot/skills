//! The drawing commands of one document, in the order they were issued.

const std = @import("std");
const Allocator = std.mem.Allocator;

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
    rows: std.MultiArrayList(Row),
    images: std.ArrayList(Stored),
    /// Every label, end to end.
    text: std.ArrayList(u8),
    drawing: usize,

    /// Two words: a point, a color, or an index into `images`.
    const Row = struct { tag: std.meta.Tag(Command), data: [2]u32 };
    const Stored = struct { id: u32, source: Rect, target: Rect, opacity: f32, tint: ?u32, label: u32, label_len: u32 };

    pub const empty: Recording = .{ .rows = .empty, .images = .empty, .text = .empty, .drawing = 0 };

    pub fn deinit(self: *Recording, gpa: Allocator) void {
        self.rows.deinit(gpa);
        self.images.deinit(gpa);
        self.text.deinit(gpa);
        self.* = undefined;
    }

    pub fn append(self: *Recording, gpa: Allocator, command: Command) Allocator.Error!void {
        try self.rows.ensureUnusedCapacity(gpa, 1);
        const data: [2]u32 = switch (command) {
            .move_to, .line_to => |p| .{ @bitCast(p.x), @bitCast(p.y) },
            .color => |rgba| .{ rgba, 0 },
            .fill => .{ 0, 0 },
            .image => |i| blk: {
                try self.images.ensureUnusedCapacity(gpa, 1);
                const at = self.text.items.len;
                try self.text.appendSlice(gpa, i.label);
                self.images.appendAssumeCapacity(.{ .id = i.id, .source = i.source, .target = i.target, .opacity = i.opacity, .tint = i.tint, .label = @intCast(at), .label_len = @intCast(i.label.len) });
                break :blk .{ @intCast(self.images.items.len - 1), 0 };
            },
        };
        self.rows.appendAssumeCapacity(.{ .tag = command, .data = data });
        self.drawing += @intFromBool(switch (command) {
            .line_to, .fill, .image => true,
            .move_to, .color => false,
        });
    }

    pub fn len(self: *const Recording) usize {
        return self.rows.len;
    }

    pub fn get(self: *const Recording, index: usize) Command {
        const d = self.rows.items(.data)[index];
        const point: Point = .{ .x = @bitCast(d[0]), .y = @bitCast(d[1]) };
        return switch (self.rows.items(.tag)[index]) {
            .move_to => .{ .move_to = point },
            .line_to => .{ .line_to = point },
            .color => .{ .color = d[0] },
            .fill => .fill,
            .image => blk: {
                const i = &self.images.items[d[0]];
                break :blk .{ .image = .{ .id = i.id, .source = i.source, .target = i.target, .opacity = i.opacity, .tint = i.tint, .label = self.text.items[i.label..][0..i.label_len] } };
            },
        };
    }

    pub fn drawingCount(self: *const Recording) usize {
        return self.drawing;
    }

    pub fn setColor(self: *Recording, index: usize, rgba: u32) void {
        self.rows.items(.data)[index][0] = rgba;
    }
};

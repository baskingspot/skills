const std = @import("std");
const Allocator = std.mem.Allocator;
pub const Kind = enum { list, symbol, number };
const Error = error{ OutOfMemory, InvalidSyntax };
fn word(source: []const u8, at: *usize) error{InvalidSyntax}![]const u8 {
    const start = at.*;
    while (at.* < source.len and std.ascii.isAlphanumeric(source[at.*])) at.* += 1;
    const text = source[start..at.*];
    if (text.len == 0) return error.InvalidSyntax;
    const digits = std.ascii.isDigit(text[0]);
    if (digits and text[0] == 48 and text.len > 1) return error.InvalidSyntax;
    for (text) |ch| if (!(if (digits) std.ascii.isDigit(ch) else std.ascii.isLower(ch))) return error.InvalidSyntax;
    return text;
}

/// Nodes in source order, so a subtree is a range.
pub const Node = enum(u32) { _ };
const Item = struct {
    tag: packed struct(u8) { kind: enum(u7) { list, symbol, number }, last: bool },
    /// The node after a list's subtree, a number's value, or where a symbol's
    /// text starts in `text`.
    data: u32,
};
pub const Tree = struct {
    items: std.MultiArrayList(Item).Slice,
    /// Every symbol, each ending in a zero byte.
    text: []u8,
    pub fn parse(gpa: Allocator, source: []const u8) Error!Tree {
        var items: std.MultiArrayList(Item) = .empty;
        errdefer items.deinit(gpa);
        var text: std.ArrayList(u8) = .empty;
        errdefer text.deinit(gpa);
        var open: [200]u32 = undefined;
        // The latest child at each depth, which is the last one when the list closes.
        var latest: [201]?u32 = @splat(null);
        var depth: usize = 0;
        var at: usize = 0;
        while (at < source.len) {
            const ch = source[at];
            if (ch == ' ' or ch == '\n') {
                at += 1;
                continue;
            }
            if (depth == 0 and items.len > 0) return error.InvalidSyntax;
            if (ch == ')') {
                if (depth == 0) return error.InvalidSyntax;
                if (latest[depth]) |i| items.items(.tag)[i].last = true;
                depth -= 1;
                items.items(.data)[open[depth]] = @intCast(items.len);
                at += 1;
                continue;
            }
            const i: u32 = @intCast(items.len);
            latest[depth] = i;
            if (ch == '(') {
                if (depth == open.len) return error.InvalidSyntax;
                open[depth] = i;
                depth += 1;
                latest[depth] = null;
                try items.append(gpa, .{ .tag = .{ .kind = .list, .last = false }, .data = 0 });
                at += 1;
                continue;
            }
            const w = try word(source, &at);
            if (std.ascii.isDigit(w[0])) {
                const v = std.fmt.parseInt(u32, w, 10) catch return error.InvalidSyntax;
                try items.append(gpa, .{ .tag = .{ .kind = .number, .last = false }, .data = v });
            } else {
                try items.append(gpa, .{ .tag = .{ .kind = .symbol, .last = false }, .data = @intCast(text.items.len) });
                try text.appendSlice(gpa, w);
                try text.append(gpa, 0);
            }
        }
        if (items.len == 0 or depth != 0) return error.InvalidSyntax;
        items.items(.tag)[0].last = true;
        try items.setCapacity(gpa, items.len);
        const bytes = try text.toOwnedSlice(gpa);
        return .{ .items = items.toOwnedSlice(), .text = bytes };
    }
    pub fn deinit(self: *Tree, gpa: Allocator) void {
        self.items.deinit(gpa);
        gpa.free(self.text);
    }
    pub fn count(self: *const Tree) u32 {
        return @intCast(self.items.len);
    }
    pub fn root(_: *const Tree) Node {
        return @fromBackingInt(@as(u32, 0));
    }
    pub fn kind(self: *const Tree, n: Node) Kind {
        return switch (self.items.items(.tag)[@backingInt(n)].kind) {
            .list => .list,
            .symbol => .symbol,
            .number => .number,
        };
    }
    pub fn number(self: *const Tree, n: Node) u32 {
        return self.items.items(.data)[@backingInt(n)];
    }
    pub fn symbol(self: *const Tree, n: Node) []const u8 {
        const rest = self.text[self.items.items(.data)[@backingInt(n)]..];
        return rest[0..std.mem.findScalar(u8, rest, 0).?];
    }
    fn end(self: *const Tree, n: Node) u32 {
        const i = @backingInt(n);
        return if (self.items.items(.tag)[i].kind == .list) self.items.items(.data)[i] else i + 1;
    }
    pub fn firstChild(self: *const Tree, n: Node) ?Node {
        const i = @backingInt(n);
        return if (self.end(n) > i + 1) @fromBackingInt(i + 1) else null;
    }
    pub fn nextSibling(self: *const Tree, n: Node) ?Node {
        return if (self.items.items(.tag)[@backingInt(n)].last) null else @fromBackingInt(self.end(n));
    }
    pub fn sum(self: *const Tree, n: Node) u64 {
        const from = @backingInt(n);
        const to = self.end(n);
        var t: u64 = 0;
        for (self.items.items(.tag)[from..to], self.items.items(.data)[from..to]) |tag, d| t += if (tag.kind == .number) d else 0;
        return t;
    }
};

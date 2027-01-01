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

pub const Node = *const Item;
const Item = struct { value: Value, next: ?*Item };
const Value = union(Kind) { list: ?*Item, symbol: []const u8, number: u32 };
pub const Tree = struct {
    top: *Item,
    total: u32,
    pub fn parse(gpa: Allocator, source: []const u8) Error!Tree {
        var at: usize = 0;
        var total: u32 = 0;
        const top = try item(gpa, source, &at, &total, 0);
        errdefer free(gpa, top);
        skip(source, &at);
        return if (at == source.len) .{ .top = top, .total = total } else error.InvalidSyntax;
    }
    fn skip(source: []const u8, at: *usize) void {
        while (at.* < source.len and (source[at.*] == ' ' or source[at.*] == '\n')) at.* += 1;
    }
    fn item(gpa: Allocator, source: []const u8, at: *usize, total: *u32, depth: u32) Error!*Item {
        skip(source, at);
        if (at.* == source.len) return error.InvalidSyntax;
        const n = try gpa.create(Item);
        n.* = .{ .value = .{ .number = 0 }, .next = null };
        errdefer free(gpa, n);
        total.* += 1;
        if (source[at.*] != '(') {
            const text = try word(source, at);
            n.value = if (std.ascii.isDigit(text[0]))
                .{ .number = std.fmt.parseInt(u32, text, 10) catch return error.InvalidSyntax }
            else
                .{ .symbol = try gpa.dupe(u8, text) };
            return n;
        }
        if (depth == 200) return error.InvalidSyntax;
        at.* += 1;
        n.value = .{ .list = null };
        var last: ?*Item = null;
        while (true) {
            skip(source, at);
            if (at.* == source.len) return error.InvalidSyntax;
            if (source[at.*] == ')') break;
            const kid = try item(gpa, source, at, total, depth + 1);
            if (last) |l| l.next = kid else n.value.list = kid;
            last = kid;
        }
        at.* += 1;
        return n;
    }
    fn free(gpa: Allocator, n: *Item) void {
        switch (n.value) {
            .list => |first| {
                var k = first;
                while (k) |kid| {
                    k = kid.next;
                    free(gpa, kid);
                }
            },
            .symbol => |s| gpa.free(s),
            .number => {},
        }
        gpa.destroy(n);
    }
    pub fn deinit(self: *Tree, gpa: Allocator) void {
        free(gpa, self.top);
    }
    pub fn count(self: *const Tree) u32 {
        return self.total;
    }
    pub fn root(self: *const Tree) Node {
        return self.top;
    }
    pub fn kind(_: *const Tree, n: Node) Kind {
        return n.value;
    }
    pub fn number(_: *const Tree, n: Node) u32 {
        return n.value.number;
    }
    pub fn symbol(_: *const Tree, n: Node) []const u8 {
        return n.value.symbol;
    }
    pub fn firstChild(_: *const Tree, n: Node) ?Node {
        return if (n.value == .list) n.value.list else null;
    }
    pub fn nextSibling(_: *const Tree, n: Node) ?Node {
        return n.next;
    }
    pub fn sum(self: *const Tree, n: Node) u64 {
        switch (n.value) {
            .number => |v| return v,
            .symbol => return 0,
            .list => |first| {
                var t: u64 = 0;
                var k: ?Node = first;
                while (k) |kid| : (k = kid.next) t += self.sum(kid);
                return t;
            },
        }
    }
};

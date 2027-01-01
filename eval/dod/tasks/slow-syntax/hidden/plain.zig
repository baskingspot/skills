//! Parsed representation of one source file in the code indexer.
const std = @import("std");
const assert = std.debug.assert;
const Allocator = std.mem.Allocator;
const testing = std.testing;

pub const Kind = enum { list, symbol, number };

/// Index into the tree's node storage. Valid until `Tree.deinit`.
pub const Node = u32;

pub const Tree = struct {
    nodes: std.ArrayList(NodeData),
    symbols: std.ArrayList(u8),

    /// `source` may be freed as soon as `parse` returns.
    pub fn parse(gpa: Allocator, source: []const u8) error{ OutOfMemory, InvalidSyntax }!Tree {
        if (source.len >= max_source_len) return error.InvalidSyntax;

        var tree: Tree = .{ .nodes = .empty, .symbols = .empty };
        errdefer tree.deinit(gpa);

        const len: u32 = @intCast(source.len);
        var pos: u32 = skipWhitespace(source, 0, len);
        if (pos == len) return error.InvalidSyntax;

        // Each frame tracks the open list and its last child so sibling
        // links can be filled in without walking the children again.
        var stack: [max_list_depth]Frame = undefined;
        var depth: u32 = 0;
        var root_seen = false;

        while (true) {
            pos = skipWhitespace(source, pos, len);
            if (pos == len) {
                if (depth != 0 or !root_seen) return error.InvalidSyntax;
                return tree;
            }

            const byte = source[pos];
            if (byte == ')') {
                if (depth == 0) return error.InvalidSyntax;
                depth -= 1;
                pos += 1;
                continue;
            }

            if (depth == 0 and root_seen) return error.InvalidSyntax;

            if (byte == '(') {
                if (depth >= max_list_depth) return error.InvalidSyntax;
                const idx = try tree.appendNode(gpa, kind_tag_list, none);
                tree.linkNode(stack[0..depth], idx);
                stack[depth] = .{ .node = idx, .last_child = none };
                depth += 1;
                if (depth == 1) root_seen = true;
                pos += 1;
                continue;
            }

            if (byte >= 'a' and byte <= 'z') {
                const start = pos;
                pos += 1;
                while (pos < len and isLetter(source[pos])) pos += 1;
                if (!isTokenBoundary(source, pos, len)) {
                    return error.InvalidSyntax;
                }
                const text = source[start..pos];
                const offset = try tree.appendSymbol(gpa, text);
                const idx = try tree.appendNode(gpa, kind_tag_symbol, offset);
                tree.linkNode(stack[0..depth], idx);
                if (depth == 0) root_seen = true;
                continue;
            }

            if (byte >= '0' and byte <= '9') {
                var value: u32 = 0;
                if (byte == '0') {
                    pos += 1;
                    if (pos < len and isDigit(source[pos])) return error.InvalidSyntax;
                } else {
                    while (pos < len and isDigit(source[pos])) {
                        const digit: u32 = source[pos] - '0';
                        if (value > (max_u32 - digit) / 10) return error.InvalidSyntax;
                        value = value * 10 + digit;
                        pos += 1;
                    }
                }
                if (!isTokenBoundary(source, pos, len)) {
                    return error.InvalidSyntax;
                }
                const idx = try tree.appendNode(gpa, kind_tag_number, value);
                tree.linkNode(stack[0..depth], idx);
                if (depth == 0) root_seen = true;
                continue;
            }

            return error.InvalidSyntax;
        }
    }

    pub fn deinit(self: *Tree, gpa: Allocator) void {
        self.nodes.deinit(gpa);
        self.symbols.deinit(gpa);
        self.* = .{ .nodes = .empty, .symbols = .empty };
    }

    /// How many nodes the tree has.
    pub fn count(self: *const Tree) u32 {
        return @intCast(self.nodes.items.len);
    }

    pub fn root(self: *const Tree) Node {
        _ = self;
        return 0;
    }

    pub fn kind(self: *const Tree, node: Node) Kind {
        return switch (self.nodes.items[node].link_kind >> index_bits) {
            kind_tag_list => .list,
            kind_tag_symbol => .symbol,
            kind_tag_number => .number,
            else => unreachable,
        };
    }

    /// The value of a number. Calling it on another kind is a bug.
    pub fn number(self: *const Tree, node: Node) u32 {
        assert(self.kind(node) == .number);
        return self.nodes.items[node].payload;
    }

    /// The text of a symbol, valid until `deinit`. Calling it on another kind is a bug.
    pub fn symbol(self: *const Tree, node: Node) []const u8 {
        assert(self.kind(node) == .symbol);
        const offset = self.nodes.items[node].payload;
        const data = self.symbols.items;

        var cursor: u32 = offset;
        var length: u32 = 0;
        var shift: u5 = 0;
        while (true) {
            const byte = data[cursor];
            cursor += 1;
            length |= @as(u32, byte & 0x7f) << shift;
            if (byte < 0x80) break;
            shift += 7;
        }

        const start: usize = @intCast(cursor);
        const end: usize = @intCast(cursor + length);
        return data[start..end];
    }

    /// The first child of a list. Null if it is empty or not a list.
    pub fn firstChild(self: *const Tree, node: Node) ?Node {
        const data = self.nodes.items[node];
        if ((data.link_kind >> index_bits) != kind_tag_list) return null;
        return if (data.payload == none) null else data.payload;
    }

    /// Null for the last child and for the root.
    pub fn nextSibling(self: *const Tree, node: Node) ?Node {
        const next = self.nodes.items[node].link_kind & index_mask;
        return if (next == none) null else next;
    }

    /// The sum of every number at or below `node`.
    pub fn sum(self: *const Tree, node: Node) u64 {
        return self.sumNode(node);
    }

    fn sumNode(self: *const Tree, node: Node) u64 {
        const data = self.nodes.items[node];
        return switch (data.link_kind >> index_bits) {
            kind_tag_list => blk: {
                var total: u64 = 0;
                var child = data.payload;
                while (child != none) {
                    total += self.sumNode(child);
                    child = self.nodes.items[child].link_kind & index_mask;
                }
                break :blk total;
            },
            kind_tag_symbol => 0,
            kind_tag_number => data.payload,
            else => unreachable,
        };
    }

    fn appendNode(self: *Tree, gpa: Allocator, tag: u32, payload: u32) !Node {
        const idx: u32 = @intCast(self.nodes.items.len);
        try self.nodes.append(gpa, .{
            .link_kind = (tag << index_bits) | none,
            .payload = payload,
        });
        return idx;
    }

    fn linkNode(self: *Tree, stack: []Frame, idx: Node) void {
        if (stack.len == 0) return;
        const frame = &stack[stack.len - 1];
        if (frame.last_child == none) {
            self.nodes.items[frame.node].payload = idx;
        } else {
            const previous = &self.nodes.items[frame.last_child];
            previous.link_kind = (previous.link_kind & kind_mask) | idx;
        }
        frame.last_child = idx;
    }

    fn appendSymbol(self: *Tree, gpa: Allocator, text: []const u8) !u32 {
        const offset: u32 = @intCast(self.symbols.items.len);
        const length: u32 = @intCast(text.len);
        const prefix_len = varIntLen(length);

        try self.symbols.ensureUnusedCapacity(gpa, text.len + prefix_len);

        var prefix: [5]u8 = undefined;
        var n: u32 = 0;
        var value = length;
        while (value >= 0x80) {
            prefix[n] = @intCast((value & 0x7f) | 0x80);
            n += 1;
            value >>= 7;
        }
        prefix[n] = @intCast(value);
        n += 1;

        self.symbols.appendSliceAssumeCapacity(prefix[0..n]);
        self.symbols.appendSliceAssumeCapacity(text);
        return offset;
    }
};

const index_bits = 30;
const index_mask: u32 = (@as(u32, 1) << index_bits) - 1;
const none: u32 = index_mask;
const kind_mask: u32 = @as(u32, 3) << index_bits;
const kind_tag_list: u32 = 0;
const kind_tag_symbol: u32 = 1;
const kind_tag_number: u32 = 2;
const max_list_depth = 200;
const max_source_len = 1 << 30;
const max_u32 = std.math.maxInt(u32);

const NodeData = struct {
    /// Top two bits are the kind; low 30 bits are the next-sibling index.
    link_kind: u32,
    /// List: first child. Number: value. Symbol: offset into `symbols`.
    payload: u32,
};

const Frame = struct {
    node: Node,
    last_child: u32,
};

fn skipWhitespace(source: []const u8, from: u32, len: u32) u32 {
    var pos = from;
    while (pos < len) {
        const byte = source[pos];
        if (byte != ' ' and byte != '\n') break;
        pos += 1;
    }
    return pos;
}

fn isLetter(byte: u8) bool {
    return byte >= 'a' and byte <= 'z';
}

fn isDigit(byte: u8) bool {
    return byte >= '0' and byte <= '9';
}

fn isTokenBoundary(source: []const u8, pos: u32, len: u32) bool {
    if (pos == len) return true;
    const byte = source[pos];
    return byte == ' ' or byte == '\n' or byte == '(' or byte == ')';
}

fn varIntLen(value: u32) usize {
    var remaining = value;
    var count: u32 = 1;
    while (remaining >= 0x80) : (remaining >>= 7) count += 1;
    return count;
}

test "parses leaves and lists" {
    const gpa = testing.allocator;
    var tree = try Tree.parse(gpa, "  ( sym (1 2) )");
    defer tree.deinit(gpa);
}

test "basic tree shape and values" {
    const gpa = testing.allocator;
    var tree = try Tree.parse(gpa, "(alpha 0 4294967295 (beta) ())");
    defer tree.deinit(gpa);

    try testing.expectEqual(@as(u32, 7), tree.count());
    const root = tree.root();
    try testing.expectEqual(Kind.list, tree.kind(root));
    try testing.expectEqual(@as(?Node, null), tree.nextSibling(root));

    const alpha = tree.firstChild(root).?;
    try testing.expectEqual(Kind.symbol, tree.kind(alpha));
    try testing.expectEqualStrings("alpha", tree.symbol(alpha));
    try testing.expectEqual(@as(?Node, null), tree.firstChild(alpha));

    const zero = tree.nextSibling(alpha).?;
    try testing.expectEqual(Kind.number, tree.kind(zero));
    try testing.expectEqual(@as(u32, 0), tree.number(zero));

    const big = tree.nextSibling(zero).?;
    try testing.expectEqual(Kind.number, tree.kind(big));
    try testing.expectEqual(@as(u32, 4294967295), tree.number(big));

    const nested = tree.nextSibling(big).?;
    try testing.expectEqual(Kind.list, tree.kind(nested));
    try testing.expectEqualStrings("beta", tree.symbol(tree.firstChild(nested).?));

    const empty = tree.nextSibling(nested).?;
    try testing.expectEqual(Kind.list, tree.kind(empty));
    try testing.expectEqual(@as(?Node, null), tree.firstChild(empty));
    try testing.expectEqual(@as(?Node, null), tree.nextSibling(empty));

    const expected_sum: u64 = 4294967295;
    try testing.expectEqual(expected_sum, tree.sum(root));
    try testing.expectEqual(@as(u64, 0), tree.sum(alpha));
    try testing.expectEqual(@as(u64, 0), tree.sum(nested));
    try testing.expectEqual(expected_sum, tree.sum(big));
}

test "root can be a leaf" {
    const gpa = testing.allocator;
    var tree = try Tree.parse(gpa, "hello");
    defer tree.deinit(gpa);
    try testing.expectEqual(@as(u32, 1), tree.count());
    try testing.expectEqual(Kind.symbol, tree.kind(tree.root()));
    try testing.expectEqualStrings("hello", tree.symbol(tree.root()));
    try testing.expectEqual(@as(?Node, null), tree.nextSibling(tree.root()));
    try testing.expectEqual(@as(u64, 0), tree.sum(tree.root()));

    var number_tree = try Tree.parse(gpa, "42");
    defer number_tree.deinit(gpa);
    try testing.expectEqual(@as(u32, 42), number_tree.number(number_tree.root()));
    try testing.expectEqual(@as(u64, 42), number_tree.sum(number_tree.root()));
}

test "adjacent parentheses and whitespace" {
    const gpa = testing.allocator;
    var tree = try Tree.parse(gpa, "((a)(b)12(3 4)\n)");
    defer tree.deinit(gpa);
    try testing.expectEqual(@as(u32, 9), tree.count());

    const root = tree.root();
    const a_list = tree.firstChild(root).?;
    const b_list = tree.nextSibling(a_list).?;
    const twelve = tree.nextSibling(b_list).?;
    const inner = tree.nextSibling(twelve).?;
    try testing.expectEqual(Kind.list, tree.kind(inner));
    try testing.expectEqualStrings("a", tree.symbol(tree.firstChild(a_list).?));
    try testing.expectEqualStrings("b", tree.symbol(tree.firstChild(b_list).?));
    try testing.expectEqual(@as(u32, 12), tree.number(twelve));
    try testing.expectEqual(@as(u64, 19), tree.sum(root));
}

test "long symbol uses multi-byte length prefix" {
    const gpa = testing.allocator;
    var text_buf: [300]u8 = undefined;
    @memset(&text_buf, 'q');
    var src_buf: [304]u8 = undefined;
    src_buf[0] = '(';
    @memcpy(src_buf[1..301], &text_buf);
    src_buf[301] = ')';
    var tree = try Tree.parse(gpa, src_buf[0..302]);
    defer tree.deinit(gpa);
    try testing.expectEqualStrings(text_buf[0..300], tree.symbol(tree.firstChild(tree.root()).?));
}

test "list depth limit is 200" {
    const gpa = testing.allocator;
    var deep: [400]u8 = undefined;
    @memset(&deep, '(');
    @memset(deep[200..400], ')');
    var tree = try Tree.parse(gpa, deep[0..400]);
    defer tree.deinit(gpa);
    try testing.expectEqual(@as(u32, 200), tree.count());

    var too_deep: [402]u8 = undefined;
    @memset(&too_deep, '(');
    @memset(too_deep[201..402], ')');
    try testing.expectError(error.InvalidSyntax, Tree.parse(gpa, too_deep[0..402]));
}

test "invalid syntax" {
    const gpa = testing.allocator;
    const invalid = [_][]const u8{
        "",
        "   \n  ",
        "12ab",
        "ab12",
        "00",
        "01",
        "4294967296",
        "999999999999999999999999",
        "() extra",
        "(a))",
        "(a",
        "a b",
        "(a b))",
        "12 34",
        ")",
        "(",
        "(a]",
        "(A)",
        "(a_b)",
        "\t",
    };
    for (invalid) |source| {
        try testing.expectError(error.InvalidSyntax, Tree.parse(gpa, source));
    }
}

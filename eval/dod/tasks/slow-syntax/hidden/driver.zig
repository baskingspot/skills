const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Plain = @import("plain");
const Dense = @import("dense");
const Allocator = std.mem.Allocator;

pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return c.bench(Case, Lib, Plain, Dense, files * per_file);
    try c.checked(check);
}

const files = 50;
const per_file = 20_000;
const scratch = std.heap.page_allocator;

/// A root list holding exactly `nodes - 1` more nodes.
fn generate(gpa: Allocator, r: std.Random, nodes: u32, max_depth: u32) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.append(gpa, '(');
    var depth: u32 = 1;
    for (1..nodes) |_| {
        while (depth > 1 and r.uintLessThan(u8, 5) == 0) : (depth -= 1) try out.append(gpa, ')');
        if (r.boolean()) try out.append(gpa, '\n');
        try out.append(gpa, ' ');
        switch (r.uintLessThan(u8, 4)) {
            0 => if (depth < max_depth) {
                try out.append(gpa, '(');
                depth += 1;
            } else try out.append(gpa, 'x'),
            1, 2 => for (0..r.intRangeAtMost(u8, 1, 11)) |_| try out.append(gpa, r.intRangeAtMost(u8, 'a', 'z')),
            else => try out.print(gpa, "{d}", .{r.int(u32) >> r.int(u5)}),
        }
    }
    for (0..depth) |_| try out.append(gpa, ')');
    return out.toOwnedSlice(gpa);
}

/// Every node in order, through the public API.
fn walk(tree: anytype, node: anytype, h: *u64) void {
    h.* = h.* *% 31 +% @backingInt(tree.kind(node));
    switch (tree.kind(node)) {
        .number => h.* +%= tree.number(node),
        .symbol => {
            const s = tree.symbol(node);
            h.* +%= s.len *% 256 + s[0];
        },
        .list => {
            var kid = tree.firstChild(node);
            while (kid) |k| : (kid = tree.nextSibling(k)) walk(tree, k, h);
        },
    }
}

fn Case(comptime L: type) type {
    return struct {
        trees: [files]L.Tree,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var self: @This() = undefined;
            for (&self.trees) |*t| {
                const source = try generate(scratch, prng.random(), per_file, 150);
                defer scratch.free(source);
                t.* = try .parse(gpa, source);
            }
            return self;
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var h: u64 = 0;
            for (&self.trees) |*t| {
                walk(t, t.root(), &h);
                // Subtrees, because a single stored total would answer the root.
                var kid = t.firstChild(t.root());
                while (kid) |k| : (kid = t.nextSibling(k)) h = h *% 31 +% t.sum(k);
            }
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            for (&self.trees) |*t| t.deinit(gpa);
        }
    };
}

fn sameNode(a: *const Lib.Tree, an: Lib.Node, b: *const Plain.Tree, bn: Plain.Node) !void {
    if (@backingInt(a.kind(an)) != @backingInt(b.kind(bn))) return error.Kind;
    if (a.sum(an) != b.sum(bn)) return error.Sum;
    switch (b.kind(bn)) {
        .number => if (a.number(an) != b.number(bn)) return error.Number,
        .symbol => if (!std.mem.eql(u8, a.symbol(an), b.symbol(bn))) return error.Symbol,
        .list => {},
    }
    var ak = a.firstChild(an);
    var bk = b.firstChild(bn);
    while (bk) |k| {
        try sameNode(a, ak orelse return error.MissingChild, b, k);
        ak = a.nextSibling(ak.?);
        bk = b.nextSibling(k);
    }
    if (ak != null) return error.ExtraChild;
}

fn same(gpa: Allocator, source: []const u8) !void {
    const copy = try gpa.dupe(u8, source);
    var a: Lib.Tree = Lib.Tree.parse(gpa, copy) catch |e| {
        gpa.free(copy);
        return e;
    };
    // The tree has to own what it needs.
    @memset(copy, '!');
    gpa.free(copy);
    defer a.deinit(gpa);
    var b: Plain.Tree = try .parse(gpa, source);
    defer b.deinit(gpa);
    if (a.count() != b.count()) return error.Count;
    if (a.nextSibling(a.root()) != null) return error.RootSibling;
    try sameNode(&a, a.root(), &b, b.root());
}

fn check(gpa: Allocator) !void {
    for ([_][]const u8{
        "a", "12",      "()",         " ( ) ",          "(a)",           "(())",         "(a(b)c)", "((a b)(1 2 3)())\n",
        "0", "(0 a 0)", "4294967295", "(a\nbc\n(d 4))", "(a b c d e f)", "(() () (()))",
    }) |s| try same(gpa, s);
    try same(gpa, &(@as([200]u8, @splat('(')) ++ @as([200]u8, @splat(')'))));
    for ([_][]const u8{
        "",     " ",      "(", ")",     "())",        "(a",     "a b", "(a)(b)",
        "12ab", "ab12",   "A", "(a-b)", "4294967296", "(a\tb)", "a)",  "() x",
        "01",   "(a 00)",
    }) |s| {
        if (Lib.Tree.parse(gpa, s)) |_| return error.Accepted else |e| if (e != error.InvalidSyntax) return e;
    }
    var prng: std.Random.DefaultPrng = .init(9);
    for (0..150) |i| {
        const source = try generate(gpa, prng.random(), @intCast(1 + i * 3), 200);
        defer gpa.free(source);
        try same(gpa, source);
    }
}

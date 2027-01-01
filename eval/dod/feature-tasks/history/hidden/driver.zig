const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Plain = @import("plain");
const Dense = @import("dense");
const Allocator = std.mem.Allocator;

pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return c.bench(Case, Lib, Plain, Dense, count);
    try c.checked(check);
}

const count = 1000;
const texts = [_][]const u8{ "", "const x = 1;", "    return error.Nope;", "}" };

fn Case(comptime L: type) type {
    return struct {
        doc: L.Document,
        prng: std.Random.DefaultPrng,
        const Self = @This();
        pub fn setup(gpa: Allocator) !Self {
            var doc: L.Document = .empty;
            for (0..count) |i| try doc.insert(gpa, i, texts[i % texts.len]);
            return .{ .doc = doc, .prng = .init(1) };
        }
        pub fn pass(self: *Self, gpa: Allocator) !u64 {
            const r = self.prng.random();
            for (0..100) |i| try self.doc.replace(gpa, r.uintLessThan(usize, count), texts[i % texts.len]);
            var h: u64 = 0;
            for (0..count) |i| h = h *% 31 +% self.doc.line(i).len;
            for (0..100) |_| if (!try self.doc.undo(gpa)) return error.Undo;
            return h;
        }
        pub fn deinit(self: *Self, gpa: Allocator) void {
            self.doc.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var prng: std.Random.DefaultPrng = .init(5);
    const r = prng.random();
    for (0..30) |_| {
        var a: Lib.Document = .empty;
        defer a.deinit(gpa);
        var b: Plain.Document = .empty;
        defer b.deinit(gpa);
        for (0..200) |_| {
            const text = texts[r.uintLessThan(usize, texts.len)];
            const n = b.len();
            switch (r.uintLessThan(u8, 8)) {
                0...2 => {
                    const i = r.uintAtMost(usize, n);
                    try a.insert(gpa, i, text);
                    try b.insert(gpa, i, text);
                },
                3, 4 => if (n > 0) {
                    const i = r.uintLessThan(usize, n);
                    try a.replace(gpa, i, text);
                    try b.replace(gpa, i, text);
                },
                5 => if (n > 0) {
                    const i = r.uintLessThan(usize, n);
                    try a.delete(gpa, i);
                    try b.delete(gpa, i);
                },
                else => if (try a.undo(gpa) != try b.undo(gpa)) return error.Undo,
            }
            try same(&a, &b);
        }
        while (try b.undo(gpa)) {
            if (!try a.undo(gpa)) return error.Undo;
            try same(&a, &b);
        }
        if (try a.undo(gpa) or a.len() != 0) return error.NotEmpty;
    }
}

fn same(a: *const Lib.Document, b: *const Plain.Document) !void {
    if (a.len() != b.len()) return error.Length;
    for (0..b.len()) |i| if (!std.mem.eql(u8, a.line(i), b.line(i))) return error.Line;
}

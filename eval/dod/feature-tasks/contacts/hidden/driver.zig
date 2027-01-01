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

const count = 6000;

fn contacts(comptime L: type, gpa: Allocator, r: std.Random, n: usize, distinct: u32) ![]L.Contact {
    const out = try gpa.alloc(L.Contact, n);
    for (out) |*x| {
        const id = r.uintLessThan(u32, distinct);
        const upper = r.boolean();
        x.* = .{
            .name = try gpa.dupe(u8, if (upper) "Ann" else "Bo"),
            .email = if (upper) try std.fmt.allocPrint(gpa, "PERSON.{d}@Example.com", .{id}) else try std.fmt.allocPrint(gpa, "person.{d}@example.com", .{id}),
            .phone = try std.fmt.allocPrint(gpa, "{d}", .{r.int(u16)}),
        };
    }
    return out;
}

fn Case(comptime L: type) type {
    return struct {
        input: []L.Contact,
        const Self = @This();
        pub fn setup(_: Allocator) !Self {
            var prng: std.Random.DefaultPrng = .init(1);
            return .{ .input = try contacts(L, std.heap.page_allocator, prng.random(), count, count * 4) };
        }
        pub fn pass(self: *Self, gpa: Allocator) !u64 {
            var book: L.Book = .empty;
            defer book.deinit(gpa);
            return try book.import(gpa, self.input);
        }
        pub fn deinit(_: *Self, _: Allocator) void {}
    };
}

fn check(gpa: Allocator) !void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    for (0..60) |round| {
        var a: Lib.Book = .empty;
        defer a.deinit(gpa);
        var b: Plain.Book = .empty;
        defer b.deinit(gpa);
        for (0..3) |_| {
            const ai = try contacts(Lib, arena, a_prng.random(), round, 40);
            const bi = try contacts(Plain, arena, b_prng.random(), round, 40);
            if (try a.import(gpa, ai) != try b.import(gpa, bi)) return error.Count;
            for (ai) |x| for ([_][]const u8{ x.name, x.email, x.phone }) |s| @memset(@constCast(s), '#');
        }
        // Through the public API only, because the fields are the author's.
        for (b.contacts.items) |want| {
            const got = a.find(want.email) orelse return error.Find;
            if (!std.mem.eql(u8, got.name, want.name) or !std.mem.eql(u8, got.email, want.email) or !std.mem.eql(u8, got.phone, want.phone)) return error.Contact;
        }
        if (a.find("nobody@example.com") != null) return error.Found;
        if (b.contacts.items.len > 0) {
            const old = b.contacts.items[0];
            a.add(gpa, .{ .name = "x", .email = old.email, .phone = "1" }) catch |e| if (e != error.DuplicateEmail) return e else continue;
            return error.AddedDuplicate;
        }
    }
}

const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Plain = @import("plain");
const Dense = @import("dense");
const Allocator = std.mem.Allocator;

pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return;
    try c.checked(check);
}

fn check(gpa: Allocator) !void {
    const none = try Lib.convert(gpa, &.{});
    defer gpa.free(none);
    if (none.len != 0) return error.Empty;
    const got = try Lib.convert(gpa, &.{ .{ .amount = 3, .code = "EUR".* }, .{ .amount = 4_000_000_000, .code = "DKK".* }, .{ .amount = 1, .code = "SEK".* }, .{ .amount = 7, .code = "NOK".* } });
    defer gpa.free(got);
    if (!std.mem.eql(u64, got, &.{ 3405, 608_000_000_000, 100, 672 })) return error.Values;
    if (Lib.convert(gpa, &.{ .{ .amount = 1, .code = "SEK".* }, .{ .amount = 1, .code = "USD".* } })) |_| return error.Accepted else |e| if (e != error.UnknownCurrency) return e;
}

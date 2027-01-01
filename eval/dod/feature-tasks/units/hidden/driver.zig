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

fn check(_: Allocator) !void {
    if (try Lib.totalGrams(&.{}) != 0) return error.Empty;
    if (try Lib.totalGrams(&.{ .{ .count = 2, .unit = "lb" }, .{ .count = 3, .unit = "g" }, .{ .count = 1, .unit = "st" } }) != 7261) return error.Total;
    if (try Lib.totalGrams(&.{.{ .count = 4_000_000_000, .unit = "st" }}) != 25_400_000_000_000) return error.Large;
    if (Lib.totalGrams(&.{ .{ .count = 1, .unit = "g" }, .{ .count = 1, .unit = "cup" } })) |_| return error.Accepted else |e| if (e != error.UnknownUnit) return e;
}

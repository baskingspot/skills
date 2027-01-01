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
    const none = try Lib.render(gpa, &.{});
    defer gpa.free(none);
    if (none.len != 0) return error.Empty;
    const got = try Lib.render(gpa, &.{ .{ .nurse = "Kim", .shift = "early" }, .{ .nurse = "Bo Ek", .shift = "night" }, .{ .nurse = "Kim", .shift = "late" } });
    defer gpa.free(got);
    if (!std.mem.eql(u8, got, "Kim 8h\nBo Ek 10h\nKim 7h\n")) return error.Text;
    if (Lib.render(gpa, &.{ .{ .nurse = "Kim", .shift = "early" }, .{ .nurse = "Bo", .shift = "lunch" } })) |_| return error.Accepted else |e| if (e != error.UnknownShift) return e;
}

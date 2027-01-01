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
    var g: Lib.Group = .init(.{ "SWE".*, "JPN".*, "BRA".*, "GHA".* });
    g.play(&.{});
    g.play(&.{
        .{ .home = "SWE".*, .away = "JPN".*, .home_goals = 2, .away_goals = 1 },
        .{ .home = "BRA".*, .away = "GHA".*, .home_goals = 0, .away_goals = 0 },
        .{ .home = "JPN".*, .away = "BRA".*, .home_goals = 1, .away_goals = 4 },
    });
    g.play(&.{.{ .home = "GHA".*, .away = "SWE".*, .home_goals = 1, .away_goals = 3 }});
    const want = [_]struct { [3]u8, u8 }{ .{ "SWE".*, 6 }, .{ "JPN".*, 0 }, .{ "BRA".*, 4 }, .{ "GHA".*, 1 } };
    for (want) |w| if (g.pointsOf(w[0]) != w[1]) return error.Points;
    if (g.pointsOf("FRA".*) != null) return error.Unknown;
}

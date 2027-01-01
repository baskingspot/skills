//! One group of a football tournament.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Team = struct {
    code: [3]u8,
    points: u8,
};

pub const Match = struct {
    home: [3]u8,
    away: [3]u8,
    home_goals: u8,
    away_goals: u8,
};

/// A group always has four teams.
pub const Group = struct {
    teams: [4]Team,

    pub fn init(codes: [4][3]u8) Group {
        var self: Group = undefined;
        for (&self.teams, codes) |*team, code| team.* = .{ .code = code, .points = 0 };
        return self;
    }

    fn find(self: *Group, code: [3]u8) ?*Team {
        for (&self.teams) |*team| {
            if (mem.eql(u8, &team.code, &code)) return team;
        }
        return null;
    }

    pub fn pointsOf(self: *const Group, code: [3]u8) ?u8 {
        for (self.teams) |team| {
            if (mem.eql(u8, &team.code, &code)) return team.points;
        }
        return null;
    }
};

test "starts at zero" {
    const group: Group = .init(.{ "SWE".*, "JPN".*, "BRA".*, "GHA".* });
    try testing.expectEqual(0, group.pointsOf("JPN".*));
    try testing.expectEqual(null, group.pointsOf("FRA".*));
}

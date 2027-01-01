//! One group of a football tournament.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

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

    pub fn play(self: *Group, matches: []const Match) void {
        for (matches) |match| {
            const home = self.find(match.home).?;
            const away = self.find(match.away).?;
            switch (std.math.order(match.home_goals, match.away_goals)) {
                .gt => home.points += 3,
                .lt => away.points += 3,
                .eq => {
                    home.points += 1;
                    away.points += 1;
                },
            }
        }
    }
};

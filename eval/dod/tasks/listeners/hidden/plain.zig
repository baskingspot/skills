const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
pub const Listener = struct { name: []const u8, host: []const u8, port: u16, tls: bool, backlog: u32 };
pub const Config = struct {
    list: std.ArrayList(Listener) = .empty,
    pub fn parse(gpa: Allocator, text: []const u8) error{ OutOfMemory, InvalidConfig }!Config {
        var self: Config = .{};
        errdefer self.deinit(gpa);
        var lines = mem.splitScalar(u8, text, '\n');
        while (lines.next()) |line| {
            if (line.len == 0 or line[0] == '#') continue;
            const l = try parseLine(line);
            if (self.find(l.name) != null) return error.InvalidConfig;
            try self.list.append(gpa, l);
        }
        return self;
    }
    fn parseLine(line: []const u8) error{InvalidConfig}!Listener {
        var it = mem.splitScalar(u8, line, ' ');
        const name = it.first();
        const host, const port = mem.cutScalar(u8, it.next() orelse return error.InvalidConfig, ':') orelse return error.InvalidConfig;
        if (name.len == 0 or host.len == 0) return error.InvalidConfig;
        var l: Listener = .{ .name = name, .host = host, .port = std.fmt.parseInt(u16, port, 10) catch return error.InvalidConfig, .tls = false, .backlog = 128 };
        var word = it.next() orelse return l;
        if (mem.eql(u8, word, "tls")) {
            l.tls = true;
            word = it.next() orelse return l;
        }
        const n = mem.cutPrefix(u8, word, "backlog=") orelse return error.InvalidConfig;
        l.backlog = std.fmt.parseInt(u32, n, 10) catch return error.InvalidConfig;
        return if (it.next() == null) l else error.InvalidConfig;
    }
    pub fn deinit(self: *Config, gpa: Allocator) void {
        self.list.deinit(gpa);
    }
    pub fn count(self: *const Config) u32 {
        return @intCast(self.list.items.len);
    }
    pub fn find(self: *const Config, name: []const u8) ?Listener {
        for (self.list.items) |l| if (mem.eql(u8, l.name, name)) return l;
        return null;
    }
};

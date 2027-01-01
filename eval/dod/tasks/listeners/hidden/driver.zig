const std = @import("std");
const c = @import("common");
const Lib = @import("lib");
const Allocator = std.mem.Allocator;

/// Correctness only. What matters here is the shape of the code.
pub fn main(init: std.process.Init) !void {
    if (c.wantsBench(init.minimal.args)) return;
    try c.checked(check);
}

fn check(gpa: Allocator) !void {
    var cfg: Lib.Config = try .parse(gpa,
        \\# edge
        \\web 0.0.0.0:443 tls backlog=4096
        \\
        \\admin localhost:8080
        \\metrics 10.0.0.1:9100 backlog=16
        \\grpc 10.0.0.1:50051 tls
    );
    defer cfg.deinit(gpa);
    if (cfg.count() != 4) return error.Count;
    try expect(cfg.find("web"), "web", "0.0.0.0", 443, true, 4096);
    try expect(cfg.find("admin"), "admin", "localhost", 8080, false, 128);
    try expect(cfg.find("metrics"), "metrics", "10.0.0.1", 9100, false, 16);
    try expect(cfg.find("grpc"), "grpc", "10.0.0.1", 50051, true, 128);
    if (cfg.find("we") != null or cfg.find("") != null) return error.Found;

    var none: Lib.Config = try .parse(gpa, "");
    defer none.deinit(gpa);
    if (none.count() != 0) return error.Count;

    for ([_][]const u8{
        "web",                       "web host",            "web host:",
        "web :80",                   "web host:70000",      "web host:80 backlog=x",
        "web host:80 backlog=1 tls", "web host:80 tls tls", "web host:80  tls",
        "a h:1\na h:2",              " web host:80",        "ok h:1\nweb host:80 what",
    }) |bad| {
        if (Lib.Config.parse(gpa, bad)) |_| return error.Accepted else |e| if (e != error.InvalidConfig) return e;
    }
}

fn expect(got: ?Lib.Listener, name: []const u8, host: []const u8, port: u16, tls: bool, backlog: u32) !void {
    const l = got orelse return error.Missing;
    if (!std.mem.eql(u8, l.name, name) or !std.mem.eql(u8, l.host, host)) return error.Text;
    if (l.port != port or l.tls != tls or l.backlog != backlog) return error.Fields;
}

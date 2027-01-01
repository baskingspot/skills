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

const count = 2_000_000;
const labels = [_][]const u8{ "", "logo", "company header", "a chart of sales by region" };

/// `images` is how many commands in 100 are images.
fn command(comptime L: type, r: std.Random, images: u32) L.Command {
    const roll = r.uintLessThan(u32, 100);
    if (roll < images) return .{ .image = .{
        .id = r.int(u32),
        .source = c.fill(L.Rect, r),
        .target = c.fill(L.Rect, r),
        .opacity = r.float(f32),
        .tint = if (r.boolean()) r.int(u32) else null,
        .label = labels[r.uintLessThan(usize, labels.len)],
    } };
    return switch (r.uintLessThan(u32, 100)) {
        0...49 => .{ .line_to = c.fill(L.Point, r) },
        50...83 => .{ .move_to = c.fill(L.Point, r) },
        84...92 => .{ .color = r.int(u32) },
        else => .fill,
    };
}

fn digest(cmd: anytype) u64 {
    return switch (cmd) {
        .move_to => |p| c.digest(p),
        .line_to => |p| c.digest(p) +% 1,
        .color => |rgba| c.digest(rgba) +% 2,
        .fill => 3,
        .image => |i| blk: {
            var h = c.digest(i.id) +% c.digest(i.source) *% 3 +% c.digest(i.target) *% 5 +% c.digest(i.opacity) *% 7 +% c.digest(i.tint);
            for (i.label) |ch| h = h *% 31 +% ch;
            break :blk h;
        },
    };
}

fn Case(comptime L: type) type {
    return struct {
        recording: L.Recording,
        pub fn setup(gpa: Allocator) !@This() {
            var prng: std.Random.DefaultPrng = .init(1);
            var rec: L.Recording = .empty;
            for (0..count) |_| try rec.append(gpa, command(L, prng.random(), 2));
            return .{ .recording = rec };
        }
        pub fn pass(self: *@This(), _: Allocator) !u64 {
            var h: u64 = self.recording.drawingCount();
            for (0..self.recording.len()) |i| h = h *% 31 +% digest(self.recording.get(i));
            return h;
        }
        pub fn deinit(self: *@This(), gpa: Allocator) void {
            self.recording.deinit(gpa);
        }
    };
}

fn check(gpa: Allocator) !void {
    var a_prng: std.Random.DefaultPrng = .init(5);
    var b_prng: std.Random.DefaultPrng = .init(5);
    var prng: std.Random.DefaultPrng = .init(6);
    const r = prng.random();
    var a: Lib.Recording = .empty;
    defer a.deinit(gpa);
    var b: Plain.Recording = .empty;
    defer b.deinit(gpa);
    if (a.len() != 0 or a.drawingCount() != 0) return error.Empty;
    for (0..4000) |n| {
        var cmd = command(Lib, a_prng.random(), 20);
        // The recording has to own its copy of the label.
        var buffer: [64]u8 = undefined;
        if (cmd == .image) {
            @memcpy(buffer[0..cmd.image.label.len], cmd.image.label);
            cmd.image.label = buffer[0..cmd.image.label.len];
        }
        try a.append(gpa, cmd);
        @memset(&buffer, '!');
        try b.append(gpa, command(Plain, b_prng.random(), 20));
        if (a.len() != n + 1 or a.drawingCount() != b.drawingCount()) return error.Count;
        const i = r.uintAtMost(usize, n);
        if (b.get(i) == .color) {
            a.setColor(i, @intCast(n));
            b.setColor(i, @intCast(n));
        }
        if (digest(a.get(i)) != digest(b.get(i))) return error.Command;
    }
    for (0..a.len()) |i| if (digest(a.get(i)) != digest(b.get(i))) return error.Command;
}

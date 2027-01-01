//! Shared by every hidden driver: a counting allocator, a clock, and the
//! interleaved comparison of a submission against the two references.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;
const linux = std.os.linux;
const print = std.debug.print;

pub const Counting = struct {
    child: Allocator,
    live: usize,
    peak: usize,
    calls: usize,

    pub fn init(child: Allocator) Counting {
        return .{ .child = child, .live = 0, .peak = 0, .calls = 0 };
    }

    pub fn allocator(self: *Counting) Allocator {
        return .{ .ptr = self, .vtable = &.{
            .alloc = alloc,
            .resize = resize,
            .remap = remap,
            .free = free,
        } };
    }

    fn grow(self: *Counting, old: usize, new: usize) void {
        self.live = self.live - old + new;
        self.peak = @max(self.peak, self.live);
    }

    fn alloc(ctx: *anyopaque, len: usize, a: Alignment, ra: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        const p = self.child.rawAlloc(len, a, ra) orelse return null;
        self.calls += 1;
        self.grow(0, len);
        return p;
    }

    fn resize(ctx: *anyopaque, m: []u8, a: Alignment, len: usize, ra: usize) bool {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        if (!self.child.rawResize(m, a, len, ra)) return false;
        self.grow(m.len, len);
        return true;
    }

    fn remap(ctx: *anyopaque, m: []u8, a: Alignment, len: usize, ra: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        const p = self.child.rawRemap(m, a, len, ra) orelse return null;
        self.grow(m.len, len);
        return p;
    }

    fn free(ctx: *anyopaque, m: []u8, a: Alignment, ra: usize) void {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        self.child.rawFree(m, a, ra);
        self.grow(m.len, 0);
    }
};

pub fn now() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

const rounds = 15;
const names = [_][]const u8{ "lib", "plain", "dense" };

/// `Case(L)` has `setup(gpa) !Self`, `pass(*Self, gpa) !u64`, and
/// `deinit(*Self, gpa)`. Every implementation must return the same checksum.
pub fn bench(
    comptime Case: fn (type) type,
    comptime Lib: type,
    comptime Plain: type,
    comptime Dense: type,
    items: usize,
) !void {
    var counts: [3]Counting = @splat(.init(std.heap.smp_allocator));
    var lib: Case(Lib) = try .setup(counts[0].allocator());
    var plain: Case(Plain) = try .setup(counts[1].allocator());
    var dense: Case(Dense) = try .setup(counts[2].allocator());

    var best: [3]u64 = @splat(std.math.maxInt(u64));
    for (0..rounds) |round| {
        var sums: [3]u64 = undefined;
        // Each round starts one later, so no implementation always runs after
        // the same neighbour.
        for (0..3) |turn| switch ((round + turn) % 3) {
            inline 0...2 => |i| {
                const case = .{ &lib, &plain, &dense }[i];
                const start = now();
                sums[i] = try case.pass(counts[i].allocator());
                best[i] = @min(best[i], now() - start);
            },
            else => unreachable,
        };
        if (sums[0] != sums[1] or sums[1] != sums[2]) return error.ChecksumMismatch;
    }

    // Read after the passes, so memory lost to churn shows up.
    print("{{", .{});
    for (names, 0..) |name, i| print("{s}\"{s}\":{{\"live_per_item\":{d:.2},\"peak_per_item\":{d:.2},\"allocs\":{d},\"ns\":{d}}}", .{
        if (i == 0) "" else ",",
        name,
        ratio(counts[i].live, items),
        ratio(counts[i].peak, items),
        counts[i].calls,
        best[i],
    });
    print("}}\n", .{});
    lib.deinit(counts[0].allocator());
    plain.deinit(counts[1].allocator());
    dense.deinit(counts[2].allocator());
}

fn ratio(a: usize, b: usize) f64 {
    return @as(f64, @floatFromInt(a)) / @as(f64, @floatFromInt(b));
}

/// Runs `check` under the leak-checking allocator.
pub fn checked(comptime check: fn (Allocator) anyerror!void) !void {
    var safe: std.heap.SafeAllocator = .init(std.heap.page_allocator, .{});
    try check(safe.allocator());
    if (safe.deinit() != 0) return error.Leak;
    print("ok\n", .{});
}

/// Every driver has the same entry point: `bench` or the correctness check.
pub fn wantsBench(args: std.process.Args) bool {
    var it = args.iterate();
    _ = it.next();
    const arg = it.next() orelse return false;
    return std.mem.eql(u8, arg, "bench");
}

/// A value of any plain data type, drawn from `r`.
pub fn fill(comptime T: type, r: std.Random) T {
    return switch (@typeInfo(T)) {
        .int => r.int(T),
        .float => @floatFromInt(r.int(i16)),
        .bool => r.boolean(),
        .array => |a| blk: {
            var out: T = undefined;
            for (&out) |*x| x.* = fill(a.child, r);
            break :blk out;
        },
        .optional => |o| if (r.boolean()) fill(o.child, r) else null,
        .@"struct" => |s| blk: {
            var out: T = undefined;
            inline for (s.field_names) |n| @field(out, n) = fill(@FieldType(T, n), r);
            break :blk out;
        },
        else => @compileError("fill: " ++ @typeName(T)),
    };
}

/// Hashes by value, so two implementations' own types can be compared.
pub fn digest(v: anytype) u64 {
    const T = @TypeOf(v);
    return switch (@typeInfo(T)) {
        .int => mix(@as(@Int(.unsigned, @bitSizeOf(T)), @bitCast(v))),
        .float => mix(@as(@Int(.unsigned, @bitSizeOf(T)), @bitCast(v))),
        .bool => mix(@intFromBool(v)),
        .array => blk: {
            var h: u64 = 7;
            for (v) |x| h = mix(h ^ digest(x));
            break :blk h;
        },
        .optional => if (v) |x| mix(digest(x) +% 1) else 3,
        .@"struct" => |s| blk: {
            var h: u64 = 11;
            inline for (s.field_names) |n| h = mix(h ^ digest(@field(v, n)));
            break :blk h;
        },
        else => @compileError("digest: " ++ @typeName(T)),
    };
}

fn mix(x: u64) u64 {
    return (x +% 0x9e3779b97f4a7c15) *% 0xff51afd7ed558ccd ^ (x >> 29);
}

pub fn expectSame(a: anytype, b: anytype) !void {
    if (digest(a) != digest(b)) return error.Mismatch;
}

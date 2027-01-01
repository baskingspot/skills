//! Weights, as people write them in recipes.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Unit = struct {
    name: []const u8,
    grams: u32,
};

/// Every unit the kitchen scale knows.
pub const units = [_]Unit{
    .{ .name = "g", .grams = 1 },
    .{ .name = "dag", .grams = 10 },
    .{ .name = "oz", .grams = 28 },
    .{ .name = "lb", .grams = 454 },
    .{ .name = "kg", .grams = 1000 },
    .{ .name = "st", .grams = 6350 },
};

pub const Amount = struct {
    count: u32,
    unit: []const u8,
};

pub fn gramsPer(unit: []const u8) ?u32 {
    for (units) |known| {
        if (mem.eql(u8, known.name, unit)) return known.grams;
    }
    return null;
}

pub fn totalGrams(amounts: []const Amount) error{UnknownUnit}!u64 {
    var sum: u64 = 0;
    for (amounts) |amount| sum += @as(u64, gramsPer(amount.unit) orelse return error.UnknownUnit) * amount.count;
    return sum;
}

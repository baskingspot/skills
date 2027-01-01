//! Prices in the currencies our ticket machines take.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;

pub const Currency = struct {
    code: [3]u8,
    /// What one unit is worth, in öre.
    ore: u32,
};

/// The coins and notes the machines accept.
pub const currencies = [_]Currency{
    .{ .code = "SEK".*, .ore = 100 },
    .{ .code = "DKK".*, .ore = 152 },
    .{ .code = "NOK".*, .ore = 96 },
    .{ .code = "EUR".*, .ore = 1135 },
};

pub const Payment = struct {
    amount: u32,
    code: [3]u8,
};

pub fn oreFor(code: [3]u8) ?u32 {
    for (currencies) |currency| {
        if (mem.eql(u8, &currency.code, &code)) return currency.ore;
    }
    return null;
}

pub fn convert(gpa: Allocator, payments: []const Payment) error{ OutOfMemory, UnknownCurrency }![]u64 {
    const out = try gpa.alloc(u64, payments.len);
    errdefer gpa.free(out);
    for (payments, out) |payment, *ore| ore.* = @as(u64, oreFor(payment.code) orelse return error.UnknownCurrency) * payment.amount;
    return out;
}

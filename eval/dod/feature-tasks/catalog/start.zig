//! The products a shop sells.

const std = @import("std");
const mem = std.mem;
const Allocator = mem.Allocator;
const testing = std.testing;

pub const Product = struct {
    sku: []const u8,
    price_cents: u32,
};

pub const Line = struct {
    sku: []const u8,
    quantity: u32,
};

/// Owns a copy of every sku.
pub const Catalog = struct {
    products: std.ArrayList(Product),

    pub const empty: Catalog = .{ .products = .empty };

    pub fn deinit(self: *Catalog, gpa: Allocator) void {
        for (self.products.items) |product| gpa.free(product.sku);
        self.products.deinit(gpa);
        self.* = undefined;
    }

    /// Adds a product. Every sku is added once.
    pub fn add(self: *Catalog, gpa: Allocator, sku: []const u8, price_cents: u32) Allocator.Error!void {
        try self.products.ensureUnusedCapacity(gpa, 1);
        self.products.appendAssumeCapacity(.{ .sku = try gpa.dupe(u8, sku), .price_cents = price_cents });
    }

    pub fn priceOf(self: *const Catalog, sku: []const u8) ?u32 {
        for (self.products.items) |product| {
            if (mem.eql(u8, product.sku, sku)) return product.price_cents;
        }
        return null;
    }
};

test "looks up prices" {
    var catalog: Catalog = .empty;
    defer catalog.deinit(testing.allocator);
    try catalog.add(testing.allocator, "MUG", 900);
    try testing.expectEqual(900, catalog.priceOf("MUG"));
    try testing.expectEqual(null, catalog.priceOf("CUP"));
}

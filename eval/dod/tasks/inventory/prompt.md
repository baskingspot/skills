Implement `Inventory` in `src/root.zig`. It is the in-memory catalog of a warehouse service.

```zig
pub const Promo = struct {
    starts_at: u64,
    ends_at: u64,
    code: [16]u8,
    percent: u8,
};

pub const Item = struct {
    sku: u64,
    price_cents: u32,
    stock: u32,
    promo: ?Promo,
};

pub const Inventory = struct {
    pub const empty: Inventory;
    pub fn deinit(self: *Inventory, gpa: Allocator) void;
    /// Returns the item's slot. Slots count up from 0.
    pub fn add(self: *Inventory, gpa: Allocator, item: Item) Allocator.Error!u32;
    pub fn get(self: *const Inventory, slot: u32) Item;
    pub fn setStock(self: *Inventory, slot: u32, stock: u32) void;
    /// Replaces the item's promo. Null removes it.
    pub fn setPromo(self: *Inventory, gpa: Allocator, slot: u32, promo: ?Promo) Allocator.Error!void;
    /// The sum of price_cents * stock over every item. Promos do not apply.
    pub fn stockValue(self: *const Inventory) u64;
    /// How many items have a promo with starts_at <= now < ends_at.
    pub fn activePromos(self: *const Inventory, now: u64) u32;
};
```

The catalog holds about one million items, and about 2% have a promo. The process runs beside others on a small machine, so its memory matters. A dashboard calls `stockValue` and `activePromos` several times a second. `setStock` and `get` run on every order.

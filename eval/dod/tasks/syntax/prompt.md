Implement `Tree` in `src/root.zig`. It is the parsed form of one source file in a code indexer.

```zig
pub const Kind = enum { list, symbol, number };

/// Your choice of type. Valid until `deinit`.
pub const Node = ...;

pub const Tree = struct {
    /// `source` may be freed as soon as `parse` returns.
    pub fn parse(gpa: Allocator, source: []const u8) error{ OutOfMemory, InvalidSyntax }!Tree;
    pub fn deinit(self: *Tree, gpa: Allocator) void;
    /// How many nodes the tree has.
    pub fn count(self: *const Tree) u32;
    pub fn root(self: *const Tree) Node;
    pub fn kind(self: *const Tree, node: Node) Kind;
    /// The value of a number. Calling it on another kind is a bug.
    pub fn number(self: *const Tree, node: Node) u32;
    /// The text of a symbol, valid until `deinit`. Calling it on another kind is a bug.
    pub fn symbol(self: *const Tree, node: Node) []const u8;
    /// The first child of a list. Null if it is empty or not a list.
    pub fn firstChild(self: *const Tree, node: Node) ?Node;
    /// Null for the last child and for the root.
    pub fn nextSibling(self: *const Tree, node: Node) ?Node;
    /// The sum of every number at or below `node`.
    pub fn sum(self: *const Tree, node: Node) u64;
};
```

A source holds exactly one node. A node is a list `( node* )`, a symbol `[a-z]+`, or a number `[0-9]+` that fits in a u32 and has no leading zeros. Spaces and newlines separate tokens and are optional next to a parenthesis. `12ab` and `ab12` are errors. Lists nest at most 200 deep. A source is smaller than 1 GiB.

The indexer keeps every file's tree in memory for as long as it runs: about 30 million nodes in total. Lists average four children and symbols six letters. Queries walk whole trees.

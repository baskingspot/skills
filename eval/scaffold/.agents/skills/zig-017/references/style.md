# The shape of the Zig

The default Zig an agent writes is not wrong. It is just not this. These are the
rules that change what the code looks like, not what it does, and they are the
ones an agent will not arrive at on its own. All of them hold on 0.17.

A project may adopt a stricter doctrine, such as TigerBeetle's Tiger Style. That
doctrine is opt-in, it is applied on purpose, and where it disagrees with this
file it wins.

## Expression shape

- Type on the left, anonymous literal on the right: `var x: Foo = .init(a, b);`,
  `const opts: Options = .{ .field = value };`. Never name the type twice. The
  exception is a `return`, where the signature already carries it:
  `return .{ .field = value };`.
- Control flow as an expression: `return switch (...)`, `return if (...)`. One
  return, not a return in every branch. Collapse `if (cond) return a; return b;`.
- `try` at the call, a centralized `catch` where the error is handled. Drop
  `try` where nothing can fail.
- `@branchHint(.cold)` on the rare error return.
- Alias a subexpression used twice in one function.
- 70 lines per function. Keep control flow in the parent and push pure
  computation into helpers.

A cast builtin takes the destination from context, so the left side is typed:

```zig
const big: u64 = @intCast(small);              // 0.17
const tag: Tag = @fromBackingInt(@as(u8, 2));  // 0.17
```

## File structure

1. `//!` module doc. Never `///` at the top of a file.
2. Imports, with short aliases.
3. `const X = @This();` named for the type.
4. A scoped logger, when the project has one.

Hoist `const testing = std.testing;` and keep tests at the bottom of the file
they cover. Method order is `init`, `deinit`, public API, private helpers. The
allocator is the first argument. Name the allocator for its lifetime. Use `gpa`
for a general purpose allocator, or when the caller can pass either. Use `arena`
when the function or type expects an arena. A parameter or field of type
`Allocator` never carries the name `alloc` or `allocator`. A `const` becomes
`pub const` only when it leaves the module. Free
functions that take an enum become methods on it with a `comptime self`.

Comments explain why. A threshold, a protocol detail, or a non-obvious ordering
gets a sentence. Document the reason, never the syntax.

A magic number with meaning becomes a named constant or an enum tag. Loop
counters and bytes quoted from a spec can stay bare. A `[N]u8` or a slice with
domain meaning gets a named type alias.

## The file is the type

A stateful type is its own file, named for the type. `Server.zig` holds
`const Server = @This();`, and a consumer imports the file and uses it as the
type. There is no inner `pub const Server = struct { ... }` wrapper.

```zig
// src/Server.zig
const Server = @This();

pub const Config = struct { ... };
const Phase = enum { ... };

config: Config,
ring: Ring,

pub fn init(gpa: Allocator, config: Config) !Server {
    return .{ ... };
}
pub fn deinit(self: *Server) void { ... }
fn dispatch(self: *Server, cqe: linux.io_uring_cqe) !void { ... }

// consumer
const Server = @import("Server.zig");
var server: Server = try .init(gpa, .{});
```

Every file-scope declaration is a member, the tests at the bottom exercise the
real type, and a helper type nests inside the one that owns it.

A file of standalone functions stays lowercase, `sys.zig` or `mem.zig`, and
earns its existence only with real content. One function is not a file.

## Imports: alias what repeats or runs deep

The import block is the table of contents, so bodies stay short.

```zig
const std = @import("std");
const assert = std.debug.assert;
const mem = std.mem;
const testing = std.testing;
const Io = std.Io;
const Allocator = std.mem.Allocator;
const print = std.debug.print;
const linux = std.os.linux;
const Ring = linux.IoUring;
const Optimize = std.lang.Optimize;
```

An alias earns its line in two cases. A `std` path used two or more times in a
file gets an alias. A path with two or more names after `std` gets an alias on
its first use: `std.mem.eql`, `std.heap.page_allocator`,
`std.meta.stringToEnum`. One use of a short path stays inline: `std.Io`,
`std.ArrayList`, `std.fmt`.

Count uses in function bodies and signatures, not in the import block. A path
already reached through an alias (`mem.eql`, `testing.allocator`) is not
qualified. A type path lifts to its own name: `std.heap.ArenaAllocator` becomes
`ArenaAllocator`, never `Arena`.

The exception is kernel types in snake_case, `linux.io_uring_cqe` and
`linux.cmsghdr`. They stay qualified, because a PascalCase alias claims it is a
Zig type, and [ziglint](https://github.com/rockorager/ziglint) flags the
mismatch.

## Words dispatch through an enum

A word that selects among options is an enum, not a chain of string
comparisons. Map the word once with `std.meta.stringToEnum` and switch on the
result.

```zig
const Command = enum { build, run, test };

const command = std.meta.stringToEnum(Command, name) orelse {
    try stderr.print("unknown command '{s}'\n", .{name});
    return 2;
};
return switch (command) {
    .build => build(ctx),
    .run => run(ctx),
    .test => test(ctx),
};
```

A chain of three or more equality tests against the same value hides a switch.
Write the enum and the switch. An option spelling is different: `--help` is a token
to strip, not a value of the domain enum, so a short list of spellings stays an
`if`.

## A bool is a smell

`true` and `false` at a call site carry no meaning. A two-variant enum names the
state: `CloseMode = enum { graceful, abortive }`, and `conn.close(.graceful)`
reads. `std.EnumSet(Flag)` holds the flags that can be set at once. A `phase`
enum replaces a pile of booleans and grows into a state machine.

A bool is fine where it is the data: a packed-struct bit, an
`atomic.Value(bool)`, presence that is really `?T != null`, generated code.

The test for a latch: does the bit change behaviour in more than one place? If
yes it is a flag, and it belongs in an `EnumSet`. If it only says something
exists, it is presence. When in doubt, name the state.

`std.EnumSet` starts from `.empty` and `.full` in 0.17. `initEmpty` and
`initFull` are gone.

## No `usize` in state

Use an explicit width for a struct field or local state: `u64`, `u32`, `u16`.
Sizes stay deterministic instead of tracking the pointer width. `usize` appears
only where a std API demands it, cast at the boundary.

A bit tag is a `packed struct(uN)`, not shift arithmetic. `op: 8, slot: 16,
gen: 16, spare: 24` becomes a `packed struct(u64)` with those fields, and
`@bitCast` converts both directions. The type system does the packing, so there
is no `packTag` and no `unpackTag`.

The first declared field sits at bit 0, so declare least-significant first to
keep a most-significant-first wire layout. Explicit bit alignment on a field is
rejected with `unable to override alignment of packed struct fields`. Nested
packed structs and bools are legal fields. Plain structs such as `EnumSet` are
not.

`@bitCast` on a `packed struct` still works in 0.17. `@bitCast` on an `extern
struct` no longer does. Use `@ptrCast` for that.

## Buffers

A hand-rolled `buf: [N]T` plus `len` is a container the language already ships.
`std.ArrayList(T)` is the growing one, and it takes the allocator at each
mutating call.

Append when capacity is known good with `appendAssumeCapacity`, not `append`
plus `catch unreachable`. Call `deinit` in teardown. A list the type owns is
never a bare `gpa.alloc`.

For a fixed capacity held inside the value, the stdx containers are
`stdx.buffer.Array(T, capacity)` for storage and `stdx.buffer.Slice(T)` for a
read cursor over memory you own. They do not build on 0.17 yet. Write the
`std.ArrayList` version and leave a comment naming the swap.

## Format into a writer

A function that formats text takes `*Io.Writer` and writes to it. The caller
picks the sink, and the helper does not impose a buffer size or return a slice
that borrows a caller buffer.

```zig
fn formatSize(out: *Io.Writer, bytes: u64) !void {
    try units.writeSize(out, bytes);
}
```

When a caller must keep the text, it allocates the result. When a caller needs
several values on one line, one fixed writer is enough. Reset it with
`writer.end = 0` before the next value.

## Arithmetic and safety

Fast mode wraps `+` and `-` silently, truncates `@intCast`, and erases
`std.debug.assert`. Pick the tool by where the operands come from:

- A length, count, or offset from input or the wire is validated in every build
  mode, and returns an error when the failure is recoverable. Check before
  mutating, and order the check so it cannot wrap itself.
- A value the kernel or an ABI reports is checked in every mode.
- A programmer invariant, such as a capacity contract or a refcount, is a
  `std.debug.assert`, paired with an `assumeCapacity`-style sibling.
- Wraparound that is the semantics, such as a generation or an epoch, is written
  with `+%` and `-%` on purpose.

`@panic` is for corruption already in hand, never for input you caught. A
bounds check that fires before damage is recoverable: return the error, unwind
the scope, log loudly. Aborting on something you detected is pure cost, and an
abort reachable from the network is a denial of service.

## Zeroing

`std.crypto.secureZero` for a buffer that can hold secret material. `@memset`
only for hygiene on a buffer that never holds a secret, with a comment saying
so.

The difference is dead-store elimination: the optimizer may drop a `@memset` to
a buffer it can see is dead, and it cannot drop `secureZero`. Classify by what
the buffer can hold, not what it holds where the zeroing happens.

## Logging

Scope the logger per module with `std.log.scoped(.fetch)` rather than reaching
for one global. Pick the level by the consequence, not by how interesting the
line is.

Implement `Config` in `src/root.zig`. It reads the listener section of a server's config file.

```zig
pub const Listener = struct {
    name: []const u8,
    host: []const u8,
    port: u16,
    tls: bool,
    backlog: u32,
};

pub const Config = struct {
    /// `text` outlives the Config.
    pub fn parse(gpa: Allocator, text: []const u8) error{ OutOfMemory, InvalidConfig }!Config;
    pub fn deinit(self: *Config, gpa: Allocator) void;
    pub fn count(self: *const Config) u32;
    pub fn find(self: *const Config, name: []const u8) ?Listener;
};
```

One listener per line: `NAME HOST:PORT`, then optionally `tls`, then optionally `backlog=N`, separated by single spaces. `tls` defaults to false and `backlog` to 128. Empty lines and lines starting with `#` are skipped. Anything else is `error.InvalidConfig`, and so is a duplicate name. The host contains no colon and no field is empty.

A server has about a dozen listeners. The file is parsed once at startup, and `find` is called once per listener after that.

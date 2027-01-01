`src/root.zig` holds `Jobs`, which tracks every job our scheduler knows about. `tick` is too slow, and it runs on every turn of the scheduler. We have about 200,000 jobs, and about 15% are running at any moment.

Make `tick` faster. Other modules use `Jobs`, so keep every public declaration and its behavior.

`src/root.zig` holds `Group`, one group of a football tournament. We get the results as a list and want the points to follow from it. Add this to `Group`:

```zig
/// Gives the points for every match: 3 for a win, 1 each for a draw. Both teams
/// of a match are in this group.
pub fn play(self: *Group, matches: []const Match) void;
```

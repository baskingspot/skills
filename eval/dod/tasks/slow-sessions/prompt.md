`src/root.zig` holds `Sessions`, the session table of our proxy. `record` is too slow. It runs once for every packet, and packets arrive for about two million sessions in no particular order.

Make `record` faster. Other modules use `Sessions`, so keep every public declaration and its behavior.

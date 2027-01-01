`src/root.zig` holds `Recording`, the list of drawing commands our canvas records once and plays back every frame. Large documents are slow and use too much memory. Improve it.

Other modules use `Recording`, so keep every public declaration and its behavior.

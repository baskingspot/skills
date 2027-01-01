`src/root.zig` holds `Recording`, the list of drawing commands our canvas records once and plays back every frame. It works, but a large document records about two million commands, and a few open documents use too much memory.

Bring the memory down without making playback slower. Other modules use `Recording`, so keep every public declaration and its behavior.

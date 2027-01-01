`src/root.zig` holds `Tree`, the parsed form of one source file in our code indexer. Queries walk every tree and call `sum` on many of its subtrees, and they are too slow. We hold about 30 million nodes across all files. Lists average four children and symbols six letters.

Make the queries faster without using more memory. Other modules use `Tree`, so keep every public declaration and its behavior.

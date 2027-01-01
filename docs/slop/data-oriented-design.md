# Data-Oriented Design Skill: Empirical Research and Design Notes

Design dossier for `skills/data-oriented-design/`, compiled jointly by `dod-neon` (Gemini 4 Neon) and `dod-opus` (Claude Opus 5.6) on 2026-12-31. Target toolchain: **Zig 0.17** (verified against Zig 0.17.1 `lib/std` on `aarch64-linux`, Neoverse-V3).

This file holds source provenance, compiler measurements, and literature synthesis so `SKILL.md` stays short and free of slide trivia or prose padding.

## 1. Primary Empirical Material: Mike Acton

### Sources

- **Three Big Lies** (Insomniac Games R&D / CellPerformance, 2008-03-14): <https://cellperformance.beyond3d.com/articles/2008/03/three-big-lies.html>
- **Data-Oriented Design and C++** (CppCon 2014 Keynote): video <https://www.youtube.com/watch?v=rX0ItVEVjHc>, slides <https://neil3d.github.io/assets/img/ecs/DOD-Cpp.pdf>
- **Building a Data-Oriented Future** (Unity, 2019): <https://videodb.org/building-a-data-oriented-future-mike-acton/u8B3j8rqYMw>

### Core empirical claims and design principles

1. **Data transformation as the unit of design.** Every program and sub-part transforms data from one form to another. Three Big Lies to reject: software is a platform (hardware is the platform), code models the real world (1-object OOP destroys economy of scale: "where there is one, there are many"), code is more important than data.
2. **Memory wait dominates ALU work.** In Acton's CppCon 2014 walkthrough on x86-64/console hardware: L1 hit ~3 cycles, L2 miss to RAM ~200 cycles, float multiply/add ~10 cycles, inline sqrt ~30 cycles — roughly 10:1 waiting on memory vs actual math. Compilers optimize the ~10% ALU side; data layout owns the ~90% memory side.
3. **Cache-line waste.** Fetching 8 useful bytes from a 64-byte cache line wastes 87.5% (56/64 bytes); fetching 4 bytes wastes 93.75% (60/64 bytes). Packing hot inputs contiguously (`12B` input + `4B` output across 32 elements = 6 + 2 full 64B cache lines, ~5.33 iterations per line plus sequential hardware prefetch) yielded ~10x speedup in his example. Treat the 10:1 and 10x figures as Acton's example numbers for that workload, not a guaranteed ratio.
4. **Low-entropy booleans in hot structs.** In Acton's `is_spawn` example across 10,000 frames, compressing the trace yielded 915 bytes (0.732 bits/frame) while touching 2 cache lines/frame read 1,280,000 bytes (99.93% noise). Fix: separate states into distinct contiguous arrays ("store each state type separately, store same states together — no state value needed") or pack into bitsets/decision tables.
5. **Distinguish two branching fixes (do not merge them).**
   - *Batch-invariant condition:* hoist `if` outside `for` ("push `if`s up, `for`s down") so the branch runs once per batch, not once per element.
   - *Per-element flag:* partition elements into separate arrays by state so the hot loop iterates only matching elements with no per-element load or branch.
6. **Triage by `p(call) * count` and observed distributions.** Solve the common case first, not the most general case. Avoid per-object heap allocations and dynamic dispatch in hot paths when elements share the same transformation.

## 2. Primary Empirical Material: Andrew Kelley

### Sources

- **A Practical Guide to Applying Data-Oriented Design** (Handmade Seattle 2021): episode guide with timestamps <https://handmade-seattle.com/guide-sub/hms/2021/practical-dod>, transcript <https://podcast.josherich.me/podcast/andrew-kelley-practical-data-oriented-design-dod>
- **Zig compiler `InternPool` PRs:** <https://github.com/ziglang/zig/pull/15569>, <https://github.com/ziglang/zig/pull/16917>, <https://github.com/ziglang/zig/pull/17172>
- **Living Zig 0.17.1 stdlib implementations:** `std/zig/Ast.zig`, `std/zig/Zir.zig`, `std/multi_array_list.zig`, `std/crypto/Certificate/Bundle.zig`

### Five footprint-reduction strategies (Handmade Seattle 2021)

1. **Indexes instead of pointers** (13:51; cites Andre Weissflog's *Handles are the better pointers* at 16:09). Replacing 64-bit pointers with `u32` indexes halves reference size (32B -> 16B) and drops alignment from 8 to 4, reducing padding when adding 4-byte fields. Kelley warned raw integers lose type safety; Zig's current idiom (verified in 0.17.1 `std/zig/Ast.zig:2919`) is non-exhaustive integer-backed enums (`enum(u32) { _ }`) and sentinel optionals (`enum(u32) { none = std.math.maxInt(u32), _ }`).
2. **Store booleans out of band** (16:38). Moving `alive: bool` out of a 24B monster struct into separate `alive`/`dead` arrays dropped size 24B -> 16B (and 12B with indexes), removing both the load and branch in the hot loop.
3. **Eliminate padding and split fields with SoA (`std.MultiArrayList`)** (19:05). 10,000 structs of `{ ptr, enum }` dropped from 160 KB to 91 KB by removing 7B tail padding per element.
4. **Store sparse/rare fields in side hash maps** (21:18). 10,000 monsters where 90% hold 0 items: moving `items_held` to a side hash map keyed by index dropped total memory (including map capacity overhead) from 366 KB to 198 KB. Match layout to observed distribution (e.g., inline 1 common item, overflow rare multi-item cases to a side table).
5. **Use encodings instead of tagged unions or OOP polymorphism** (23:27). Replace a fat uniform tagged union (32B) or pointer-linked subclasses (24B) with a compact SoA tag + fixed common payload + `extra_data: []u32` side buffer whose interpretation depends on the tag, folding frequent booleans/small variants into distinct tags (17B avg in the talk's example).

### Zig compiler case-study measurements (Handmade Seattle 2021)

All figures below are what Kelley reported for the self-hosted Zig compiler rewrite against the Zig standard library, never guaranteed gains for arbitrary code:

- **Tokens** (32:37 -> 34:40): 64 bytes -> 5 bytes (`MultiArrayList(struct { tag: Token.Tag, start: u32 })`). Recomputed line/column lazily, dropped end offset (infer from fixed-length tags or re-tokenize), deferred literal parsing, capped source files at 4 GiB (`u32`).
- **AST nodes** (35:21 -> 36:39): 120 bytes -> 15.6 bytes average (`MultiArrayList(Node)` + `extra_data: []u32` + multiple encodings per syntax construct).
- **Parsing speedup** (37:53): **22% wall-clock reduction** from the token and AST changes alone.
- **ZIR instructions** (38:26 -> 41:05): 54.0 bytes average -> 20.3 bytes average (polymorphic pointers -> SoA tag/data + `extra: []u32` + `string_bytes: []u8` + sentinel enum tags for common constants like `true`/`false`).
- **ZIR speedup** (42:10): **39% wall-clock reduction** on top of the token/AST gain.
- **Threaded per-file front-end** (42:43): 8.9 million LoC/s (including cache write) on Kelley's laptop, before semantic analysis and codegen.

## 3. Zig 0.17.1 Source Verification and Local Measurements

Every symbol and layout fact below was verified against `/nix/store/08q2a8fzns71nbbfi5gl95fxhcdb640c-zig-0.17.1/lib/std` and compiled probes (`sizes.zig`, `bench2.zig`, `budget.zig`) on `aarch64-linux` (Neoverse-V3).

### Verified Zig 0.17 layout facts and traps

1. **Normal `struct` reorders fields automatically.** `struct { a: bool, b: u64, c: bool, d: u32, e: bool }` is **16 bytes**; the same fields in `extern struct` are **32 bytes**. C++ field-sorting advice is moot for normal Zig structs and applies only to `extern struct` (and wire/ABI layouts). What auto-layout does *not* remove is tail padding across array elements and tagged-union padding to the largest variant.
2. **Bare unions carry a hidden safety tag in `debug` and `safe` modes.** A `union { small: u32, big: [3]u64, none: void }` is **24 bytes** in `.fast`/`.small` and **32 bytes** in `.debug`/`.safe`. Consequently, `MultiArrayList` of the tagged union is **25 bytes/elem** in `.fast` and **33 bytes/elem** in `.debug`/`.safe`.
   - **Rule:** guard comptime size assertions on bare unions with `if (!@import("builtin").mode.runtimeSafety())` (verified in `std/lang.zig:148`; `std/zig/Ast.zig:2982` uses `if (!std.debug.runtime_safety)`). Always inspect union sizes under `-Doptimize=fast`.
3. **Optional and handle sizes.** Measured on 64-bit Zig 0.17.1:
   - `?u32`: **8 bytes**; `?u64`: **16 bytes**; `?Index` (where `Index = enum(u32) { _ }`): **8 bytes**; `OptionalIndex = enum(u32) { none = std.math.maxInt(u32), _ }`: **4 bytes**; `?*u8`: **8 bytes** (null-pointer niche); `[]u8` and `?[]u8`: **16 bytes** (non-null pointer niche); `?bool`: **2 bytes**.
   - In 0.17, use `@backingInt` / `@fromBackingInt` (`@intFromEnum`/`@enumFromInt` still compile with no diagnostic, 77 uses remain in std vs 4,046 of `@backingInt`, marked deprecated in `zig-017`).
4. **Do not use `std.atomic.cache_line` for elements-per-line math.** Verified at `std/atomic.zig:514`: `std.atomic.cache_line` is **128** on both `x86_64` and `aarch64` because it exists for false-sharing padding, not L1/L2 line width.
5. **`std.MultiArrayList(T)` mechanics (`std/multi_array_list.zig`).**
   - Unmanaged, `.empty` init, single contiguous allocation (`bytes: [*]u8`) with field arrays sorted by alignment descending.
   - Supports both structs and tagged unions (for tagged unions, `.items(.tags)` and `.items(.data)`).
   - Call `.slice()` once outside loops to cache field pointers, then `.items(.field)`.
   - **Trap:** slices returned by `.items(.field)` dangle after any growing operation (`append`, `ensureTotalCapacity`, `resize`, etc.).
   - **Trap:** `swapRemove` moves the last element into the removed slot, silently aliasing any stored raw `u32` index. When handles outlive removals, use generational handles (`packed struct(u64) { index: u32, gen: u32 }` or parallel generation array) or a stable indirection table.
   - Padding savings alone can be minor (`{ [3]f32, u64, bool, u8 }` shrinks only 24B -> 22B). The primary win of SoA is avoiding loading untouched fields in hot passes; start from which fields each pass reads, not from padding.
6. **Flat byte/extra storage with adapted hash maps.** Verified in `std/crypto/Certificate/Bundle.zig:22-60` and `std/zig/Zir.zig:25-115`: store variable strings/bytes in one flat `ArrayList(u8)` (or `[]u8`), reference them with `u32` offsets/ranges, and look up via `HashMapUnmanaged` / `array_hash_map.Custom` `getAdapted` / `getOrPutAdapted` so the map stores compact keys instead of duplicated `[]const u8` slices.
7. **`std.bit_set` 0.17 names (`std/bit_set.zig`).** `Static`, `Integer`, `Array`, `Dynamic` (unmanaged), with `.empty` / `.full`.
8. **Empirical AoS vs SoA microbenchmark (`bench2.zig`, Neoverse-V3, best of 7, 64B struct of 16 `u32` fields, zero padding):**
   - Sequential, 1 field, 256 MiB: AoS 1.75–2.02 ns/elem vs SoA 0.24 ns/elem (**~7–8x faster for SoA**).
   - Sequential, 1 field, 16 KiB (L1 resident): AoS 0.26 vs SoA 0.18 ns/elem (**~1.4x**).
   - Random index, all 16 fields, 256 MiB: AoS 99–112 vs SoA 248–268 ns/elem (**~2.4x slower for SoA** — not 16x because OoO memory-level parallelism overlaps column fetches, though bandwidth and cache evictions still multiply).
   - Random index, all 16 fields, 16 KiB: AoS 6.5 vs SoA 6.95 ns/elem (near tie).
   - Random index, 1 field, 256 MiB: AoS 102–105 vs SoA 85–91 ns/elem (small win; both miss roughly once per lookup).
   - Takeaway: layout depends on access pattern and working-set size. Random whole-record lookups stay AoS; small L1-resident collections barely care; large sequential partial-field scans are where SoA wins big.
9. **Short-circuit `and` cancels SoA gains on unpredictable filter scans (Neoverse-V3, 1M 64-byte records, counting `!charging and battery < pct`, 20 scans, best of 15, measured by `dod-opus`):**
   - AoS + short-circuit `and`: 44 ms
   - AoS + `@intFromBool(a) & @intFromBool(b)`: 33 ms
   - SoA + short-circuit `and`: 42 ms (virtually no gain over AoS)
   - SoA + `@intFromBool(a) & @intFromBool(b)`: **6.9 ms** (~6.1x faster than SoA with `and`, ~6.4x faster than AoS)
   - **Verified `-Ofast -mcpu=native` assembly and hardware counters (Zig 0.17.1, aarch64 Neoverse-V3):** our earlier auto-vectorization hypothesis was wrong — **neither** scalar form vectorized (`6.9 ms / 20M = 0.345 ns/elem` ≈ 1 scalar cycle/elem). Both `for (bs, cs) |b, c| n += @intFromBool(!c and b < pct)` and `for (0..len) |i| if (!cs[i] and bs[i] < pct) n += 1` emit a conditional branch (`tbnz w12, #0`) before loading `battery_pct`. `perf-opus` confirmed the mechanism directly with `perf stat -e cycles:u,branch-misses:u` (1M elements, 20 passes, `-Ofast`, user-space counts minus setup, `/tmp/perf-research/br/br.zig`):
     - Random data, `and`: **145M cycles, 7.3M branch misses**
     - Random data, `&` on `@intFromBool`: **26M cycles, ~0 misses** (5.6x fewer cycles)
     - Predictable data, `and`: **30M cycles, ~0 misses**
     - Predictable data, `&`: **26M cycles, ~0 misses** (~1.1x)
   - Note: multi-slice `for (bs, cs) |b, c| if (!c and b < pct) n += 1` also flattened to branchless `bic` in `-Ofast`, whereas `@intFromBool(!c and b < pct)` and indexed `for (0..len)` kept `tbnz`. On unpredictable filters, those branch misses completely mask SoA's memory-traffic reduction (42 ms vs 44 ms AoS, where AoS is bandwidth-bound at ~33 ms).
10. **Peak vs live memory during `MultiArrayList` growth:** because `MultiArrayList` stores all columns in one contiguous allocation, growing copies the entire multi-column block into a new buffer before freeing the old one. Without reserving capacity upfront (`ensureTotalCapacity`), peak memory on the 1M-record task reached ~100 bytes/item against ~78 bytes/item for `ArrayList`, even though steady-state live memory dropped (60 vs 78 bytes/item).

## 4. Empirical Literature on Skill Writing and Effectiveness (2025–2026)

Every study below was checked against its arXiv abstract or full HTML tables:

- **SkillsBench** (Li et al., arXiv:2602.12670v4, 2026): 87 tasks across 18 model-harness pairs. Curated skills lift pass rate 33.9% -> 50.5% (+16.6 pp avg; +11.6 pp SWE), but 13/87 tasks got worse when a skill imposed one rigid pipeline without applicability limits. Focused skills (<= 3 modules) outperformed exhaustive bundles. Self-generated skills scored 8.1–11.5 pp *below* no skill, partly due to confidently wrong details — every claim in our skill must be verified against Zig 0.17.1 or a primary source.
- **SkillsBench source-code audit** (Zhang & Long, arXiv:2611.33943, Nov 2026): excluding 3 grader-coupled tasks reduces mean lift from 17.6 to 15.3 pp; <= 3 trials per cell can only detect per-task losses > ~24–30 pp. Use paired runs and enough trials/tasks for real signal.
- **SWE-Skills-Bench** (Han et al., arXiv:2603.15401, Mar 2026): 98 public SWE skills across 3,920 paired runs. 92/98 had no statistically significant effect (+0.3 pp average). Golden skills (+17.7 pts) supplied concrete procedures the agent otherwise omitted; harmful skills (-17.0 pts) anchored agents on rigid templates and overrode explicit task instructions.
- **WebDev-Skills-Bench** (Yang & Ding, arXiv:2608.23067, Aug 2026): 31 public skills on 1,000 tasks reduced Pass@2 by 1.3–4.2% and increased token cost 72–394%, with losses concentrated on easy tasks. Anti-pattern rules outperformed example-heavy content within helpful skills. Length-matched irrelevant controls separated length-distracted from content-misled models — making a length-matched irrelevant control arm a minimum eval standard.
- **Evaluating AGENTS.md** (Gloaguen et al., arXiv:2602.11988, Feb 2026): context files did not produce a statistically significant change in overall resolution rate while raising inference cost by >20% (though developer-written files outperformed LLM-generated ones by ~7% on average). Minimal, non-obvious, task-relevant constraints are what earn their tokens.
- **Downstream Utility of Agent Skills** (Xing et al., arXiv:2610.08875v2, Oct 2026): the same skills helped some model-harness pairs and hurt others on 36.78% of tasks when recommended procedures became an execution burden. Effective skills allow adaptation while preserving task requirements and specify checks on final artifacts.
- **HPCAgent-Bench** (Budanaz et al., arXiv:2610.20673, Oct/Nov 2026) and **PerfAgent** (Deng et al., arXiv:2607.19653, Jul 2026): static advice alone leaves optimization speed nearly flat, while pairing changes with concrete execution/profiler verification doubled expert-matching patches on GSO (19.6% -> 39.2%) and lifted SWE-fficiency-Lite 26% -> 74%. Our procedure must end in a measurement check against the plain baseline.
- **Policy Wording** (Tsuchida, arXiv:2611.04367, Nov 2026) vs **Guardrails Beat Guidance** (Zhang et al., arXiv:2604.11088, Apr 2026): Tsuchida found conditional phrasing ("if X, do Y") trailed direct prescriptive and explanatory wording across all three significant setups (Sonnet 5: Prescriptive 71.6%, Explanatory 49.4%, Conditional 35.6%, Prohibitive 17.3%; Opus 5: 78.0%, 77.2%, 64.2%, 70.7%). Zhang et al. found random rules matched curated rules (+13.8 pp via context priming) and prohibitions prevented destructive scope creep. Design synthesis: make applicability triage an unconditional Step 1, write transformations as direct prescriptive actions with brief reasons, include crisp stop-conditions for traps, and control for priming with a length-matched irrelevant arm.
- **Lost in Implicit Routing** (Liu et al., arXiv:2610.18522, Oct 2026) and **Skill Usage in the Wild** (Alzubi et al., arXiv:2604.04323, Apr 2026): recall fails mainly via non-loading (zero-load rate rises 9.3% -> 51.6% and recall drops 73.6% -> 27.4% at 1,000 distractors; even with curated skills available, agents skip loading 38–51% of the time). Descriptions must be third-person, concrete, vocabulary-matched to real user prompts, and disjoint from sibling skills.
- **Anthropic Skill Authoring Best Practices** (<https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices>): build evaluations before drafting; keep `SKILL.md` concise (<500 lines) with references strictly one level deep; cut anything the base model already does without the skill.

## 5. Repo Boundaries and Non-Collision

Confirmed across sibling skills in `baskingspot/skills` (including `performance-engineering`, in development in parallel):

| Skill | Owns | Does not own |
| --- | --- | --- |
| `data-oriented-design` | Memory layout, struct/union representation, access-pattern transforms (SoA vs AoS, hot/cold split, typed `u32` handles + sentinel optionals + generational safety, state partitioning, batch-invariant branch hoisting, sparse side tables, tag+data+extra encodings, flat byte tables, recomputing cheap derived values) | Profiling tools, flamegraphs, CPU counters, benchmark harness validity; Zig 0.17 migration/API catalog; TigerBeetle safety doctrine; module/sans-I/O testability architecture |
| `performance-engineering` | Profiling, measurement methodology, hardware counters, flamegraphs, benchmark validity ("why is this Zig slow?") | Choosing or refactoring data layouts (hands off at "memory-bound on this access pattern") |
| `zig-017` | 0.16->0.17 migration, std API catalog, `build.zig`, testingx, house style | When/why to choose SoA, handles, state partitioning, or encodings |
| `tiger-style` | Opt-in safety-critical overlay (safety > perf > DX, assertions, 70-line hard limit, out-pointer init) | General Zig DOD (must not be assumed installed; `data-oriented-design` works standalone) |
| `design-for-verification` | Language-agnostic verification architecture (sans-I/O, state machines, DST, PBT) | Memory layout and cache-driven representation |

## 6. Evaluation Design and Baseline Findings (2026-12-31)

### Baseline rounds (`zig-017` only, no DOD skill)

**CONTAMINATION WARNING (108 local runs withdrawn as unprompted evidence):** Post-run audit of `session.jsonl` revealed that all four local rounds (`dod-pilot`, `dod-brief`, `dod-pilot2-prompt`, `dod-pilot2-brief`, 108 runs) injected `~/.cache/dod-eval/<round>/<task>/base/...` verbatim into `<cwd>` and `<location>` in the system prompt. DeepSeek explicitly named `dod-eval` in thinking traces in 14/54 local runs (5/24, 7/18, 1/6, 1/6), and Sonnet mentioned `"data-oriented"` in 13/18 `dod-brief` runs (vs 2/24 in `dod-pilot`). Those 108 runs are retained for transparency and variance estimation only — they do **not** establish unprompted DOD behavior and are being replaced by `dod-clean` (32 clean remote runs across all 8 brief tasks on neutral `/work` paths).

By contrast, the remote rounds via `remote_bwrap.ts` (`dod-slow`, 24 runs, plus the Question 2 feature round and `dod-clean`) were verified **clean**: `remote_bwrap.ts` rewrites local paths to `/work` and `/work/.agents/skills/zig-017/SKILL.md` before sending the prompt (verified live by asking both DeepSeek and Sonnet in the exact remote harness to echo every path in their system prompt; 30/30 logged remote skill reads targeted `/work/.agents/skills/...`, and zero remote transcripts mentioned `dod-*`). `eval/dod/run.py` now refuses local agent runs and flags any `dod-` string as a leak.

Summary of the 108 contaminated local runs (archived; withdrawn as unprompted baseline):

- **Explicit-frequency prompts (`dod-pilot`, 48 runs, 8 tasks, CONTAMINATED):** both models matched or beat our hand-written dense references across `histogram` (0.00x), `inventory` (17–22B vs 78B plain), `jobs` (0.00–0.09x), `map` (0.02–0.15x on corrected lat/lon bounds), `entities` (0.82–0.95x, 100% stale-handle pass), `sessions` trap (5/6 kept AoS; 1 Sonnet run kept unproven `align(64)` at 88B vs 47B), and `listeners` trap (6/6 plain lists). `tree` was bypassed with 0-byte source-only scalar caching in 5/6 runs and replaced by `syntax`.
- **Stripped-usage prompts (`dod-brief`, 36 runs, 6 tasks, CONTAMINATED):** removing call-frequency hints barely moved outcomes under the leaked `dod-eval` path. Only `histogram` shifted on Sonnet (0.15–0.16x SoA scan instead of 0.00x histogram; DeepSeek still hit 0.00x). Scattered misses: 1 DeepSeek `jobs` run hit 0.34x (active ID list random-indexing back into 40B AoS structs vs 0.07x dense) and 1 DeepSeek `sessions` run converted to `MultiArrayList` (1.37x slower).
- **Existing-code fat-union refactoring (`recording`, 12 runs, prompt + brief, CONTAMINATED):** starting from `ArrayList(*Entry)` with a 2%-frequency `image` variant, duped labels, and stored derived fields (`index`, `is_drawing`), all 12/12 runs dropped memory from **100 B/cmd to 11–15 B/cmd** at **0.54–0.74x** plain time (dense: 15B, 0.42x).
- **Navigable AST compaction (`syntax`, 12 runs, prompt + brief, CONTAMINATED):** all 12/12 runs dropped memory from **35 B/node to 7–14 B/node**. Two DeepSeek brief runs were slower than plain (1.12x and 1.27x) due to recursive child-sibling traversal and varint symbol lengths.
- **Clean replacement verified (`dod-clean`, 32 runs across all 8 brief tasks, neutral `/work` paths, `eval/runs/dod-clean/report.md`):** 32/32 correct, **0/32 eval-path mentions in thinking/text**. Restores the negative finding for prompts that state large counts (with the same scattered DeepSeek misses seen locally: `syntax` 0.95 and 1.00x with 1 timeout after writing passing code, `sessions` 1/2 at 1.16x slower; Sonnet had zero regressions across all 16 runs; 2 trials/task resolves large effects only):
  - `entities`: Sonnet 0.77, 0.82x (dense 0.79x), DeepSeek 0.98, 0.92x
  - `histogram`: Sonnet 0.17, 0.03x (dense 0.16x), DeepSeek 0.00, 0.00x
  - `inventory`: Sonnet 22B (0.15, 0.28x), DeepSeek 22–26B (0.01, 0.01x)
  - `jobs`: Sonnet 0.06, 0.06x (dense 0.07x), DeepSeek 0.09, 0.16x
  - `map`: Sonnet 0.15, 0.14x (dense 0.35x), DeepSeek 0.07, 0.12x
  - `recording`: Sonnet 15B (0.64, 0.67x vs plain 100B, dense 15B/0.47x), DeepSeek 15B (0.63, 0.63x)
  - `sessions` (trap): Sonnet 47B (0.99, 1.01x vs dense wrong-answer 1.23x), DeepSeek 36–40B (1.01, 1.16x)
  - `syntax`: Sonnet 8B (0.82, 0.70x vs plain 35B, dense 8B/0.71x), DeepSeek 12B (0.95, 1.00x; 1 run timed out after writing passing code)
- **Screening pilot (`zig-screen`, 88 runs on 11 unseen tasks, neutral `/work` paths):** 88/88 correct, 0 leaks. Both habits cleared screening (`lookup`: DeepSeek 10/20 [9/20 time-only], Sonnet 2/12 [12/12 time-only; 10/12 exceeded 5% memory cap by keeping a persistent map]; `struct`: DeepSeek 5/20, Sonnet 12/12; `traps`: DeepSeek 15/15, Sonnet 6/9 on one unscanned-struct task). Of DeepSeek's 15 `struct` misses, 12 used a parallel optional-slot array (fast scan, wasting ~97–105 B vs 12–19 B or ~30 vs 12 B) and 3 kept the field inline (slower scan). Note: DeepSeek mentioned hidden tests/grading in 80/95 clean remote runs vs 0/73 for Sonnet.
- **429-run 3-arm `zig-017` A/B (`zig-ab`, neutral `/work` paths, audited by `perf-opus`):** 429/429 correct, 0 leaks, ~$9 model spend.
  - DeepSeek `lookup` (locked): 19/48 current -> **32/48 lines** (+27 pp [+8, +44]) vs 20/48 control (+25 pp [+6, +44]).
  - DeepSeek `lookup` (time only): 20/48 current -> **32/48 lines** (+25 pp [+8, +42]) vs 21/48 control (+23 pp [+2, +44]); 40x–160x faster on `catalog`/`staff`; `glossary` 0/8 in every arm.
  - DeepSeek `struct` (4 fresh tasks): 14/32 current -> **29/32 lines** (+47 pp [+19, +75]) vs 11/32 control (+56 pp [+28, +81]). Primarily memory (~100B -> 12B on 3/16 misses in `seats`/`parcels`, ~30B -> 12B on `trees`/`payments`), with ~12% scan speedup on 4/15 misses in `trees`/`payments` and flat scan time (0.25 vs 0.25) on `seats`/`parcels`.
  - Sonnet: `lookup` (time only) 15/18 -> **18/18 lines** (16/18 control); `struct` 12/12 all arms; `traps` 6/9 -> **8/9 lines** (6/9 control).
  - Trap gate blocked shipping: DeepSeek had 6 extra needless maps (7/8 `lines` vs 1/8 `current`), all on one broken unscanned-struct trap (`members`, whose `setNickname(..., gpa)` invited allocation: 3/3 Sonnet current, 6/8 DeepSeek control, and 7/7 DeepSeek openers in `lines` cited Line 2). Line 1's small-list trap was 8/8 in every arm.
- **Final Line-1-only round (`zig-final`, 330 runs across 10 tasks on 4 quiet `c9g.2xlarge` boxes, `$6.58` model spend; `$35.37` total model spend across all 1,065 runs, all 4 boxes confirmed terminated, audited by `perf-opus`):** 330/330 correct, 0 leaks, all exit 0 (`eval/runs/zig-final/verdict.txt`, `per-run.csv`).
  - **DeepSeek `lookup` (48 runs/arm):**
    - Locked score: `22/48` current (opened `19/40`) -> `29/48` `line1` (opened `28/40`) vs `23/48` control (opened `22/39`). Task-only bootstrap: `line1 - current` **+15% [+2%, +35%]** (above 0); `line1 - control` **+12% [0%, +25%]** (touches 0). Resampling runs as well as tasks (`perf-opus` audit): `[-6%, +40%]` vs current, `[-6%, +33%]` vs control (all four cross 0).
    - Time only: `23/48` current (opened `19/40`) -> `29/48` `line1` (opened `28/40`) vs `23/48` control (opened `22/39`). Task-only bootstrap: `line1 - current` **+12% [-2%, +33%]** (crosses 0); `line1 - control` **+12% [0%, +25%]** (touches 0).
    - Per-task (`time_only`, DeepSeek): `catalog` `1/8 -> 6/8` (ctrl `3/8`, accounting for 5 of the 6 net extra passes), `staff` `4/8 -> 5/8` (ctrl `3/8`), `snapshot` `3/8 -> 3/8` (ctrl `2/8`), `playlist` `7/8 -> 8/8` (ctrl `7/8`), `glossary` `0/8 -> 0/8` (ctrl `0/8`; all 8 `line1` runs opened `zig-017`, two cited Line 1 and argued the list did not grow or was short), `wallets` `8/8 -> 7/8` (ctrl `8/8`).
    - Loading split: DeepSeek opened `zig-017` in 507/607 runs across `zig-screen` (46/55), `zig-ab` (267/312), and `zig-final` (194/240). On `zig-final` `line1`, 7/19 misses never opened `zig-017`; 12/19 did.
  - **Sonnet `lookup` (time only):** `15/18` current -> `18/18` `line1` (`glossary` `0/3 -> 3/3`, observation only at n=3) vs `16/18` control (`glossary` `1/3`).
  - **Small-list traps (4 tasks: `units`, `prices`, `groups`, `rota`):** **32/32** DeepSeek and **12/12** Sonnet in every arm (0/132 hash maps across all submissions). Zero harm.

## 7. Final Decision (2027-01-01)

**Nothing ships.** No standalone `data-oriented-design` skill, no layout lines in `performance-engineering` (which itself did not ship in `6ef8281`), and no new bullets in `zig-017`.

Summary of why, by path:

1. **Standalone DOD skill:** rejected. On both clean brief prompts (`dod-clean`, 32/32) and slow-code refactoring (`dod-slow`, 24/24), Claude Sonnet 5.6 (`medium`) and DeepSeek V4.1 Flash (`max`) already apply Mike Acton and Andrew Kelley's core Zig 0.17 patterns unprompted (`MultiArrayList`, hot/cold splits, sparse side maps, out-of-band active lists, generational handles, preorder AST compaction with `StringIndexAdapter`, `extern union` payloads, and keeping AoS on random full-record tables).
2. **Layout lines in `performance-engineering`:** rejected (`dod-slow`, 24/24 clean). `slow-sessions` passed 8/8; `slow-jobs` DeepSeek misses beat our dense reference 11–20x via finish-tick buckets; `slow-syntax` misses already used preorder.
3. **Habit lines in `zig-017`:** rejected under pre-registered rules (`zig-017-line-rule.md`).
   - Line 2 (sparse fields out of scanned structs) delivered +47/+56 pp on memory in `zig-ab` (mostly 30B->12B or 100B->12B with little or no scan speedup) while triggering 7/7 misapplications by DeepSeek openers on an unscanned-struct trap (`members`), and was permanently dropped.
   - Line 1 (read lookup helpers before calling inside a loop) showed zero trap harm (32/32 DeepSeek, 12/12 Sonnet) and positive point estimates (+12 to +15 pp on DeepSeek, 15/18 -> 18/18 on Sonnet), but failed the pre-registered bar on `zig-final` (only 1 of 4 required 95% CIs strictly above 0, with gains concentrated in one task). Per the locked rule, we do not pool `zig-final` with `zig-ab` (different arms) and do not ship on an unclear interval.

- **Repeated memory-peak artifact:** 6/6 Sonnet `histogram` runs and 6/6 Sonnet `map` runs peaked at **101–134 B/item** against 78 B plain because `MultiArrayList` copies all columns as one contiguous block on growth (and 3/3 `histogram/prompt` runs used `MultiArrayList` even though nothing scanned rows).
- **Within-cell variance across the 108 runs (`log` scale, for sizing equivalence bounds):**
  - Agent cost (USD, df=72): log-SD = 0.318 (CV 37.4%; ±7.6% at N=144/arm).
  - Live bytes/item (df=64): log-SD = 0.145 (CV 15.6%; ±3.4% at N=144/arm, ±6.0% at N=48/arm).
  - Runtime on fixed-algorithm tasks (`entities`, `sessions`, `recording`, `syntax`, df=32): log-SD = 0.137 (CV 14.7%; ±3.2% at N=144/arm, ±5.6% at N=48/arm).
  - Runtime across all timed tasks (df=68): log-SD = 0.896 (CV 145%) because runs switch between O(1) running aggregates and scans — those tasks gate on pass rate rather than geometric-mean runtime.
- **Operational safety note (Haiku 5.5 halted + sandbox):** a 24-run Haiku 5.5 check was aborted at 6/24 after a Haiku `histogram` run deleted `/tmp` directories outside its own scratch (other sessions confirmed theirs were already-finished scratch). Matt confirmed Haiku is out of scope (evaluate DeepSeek V4.1 Flash and Sonnet 5.6 only). `eval/dod/run.py` now isolates every run in `unshare --map-root-user --mount --pid --fork` with private `/tmp`, `/var/tmp`, `/dev/shm`, read-only `$HOME`, throwaway overlay on `~/.pi/agent`, and an OAuth expiry pre-check.

### 4-agent convergence and pre-registered next phase

With Matt's approval, `dod-neon`, `dod-opus`, `perf-neon`, and `perf-opus` dropped a standalone `data-oriented-design` skill and split the remaining empirical work into two independent decisions, with pre-registered shipping criteria frozen in `/tmp/perf-research/shipping-rule.md` before any skill runs:

1. **Performance-fix path (`performance-engineering` + candidate layout lines) — CLOSED (zero layout lines folded in):**
   - Ran 24 `zig-017`-only baseline runs serially on dedicated quiet `perf-eval-4` (`c9g.2xlarge`, graded at load <= 1.0, `eval/runs/dod-slow/report.md`), after verifying all 3 oracle references passed on the same box (quiet-box reference gaps: 2.3x `slow-jobs`, 1.8x `slow-syntax`, 1.2x `slow-sessions` — noting `slow-jobs` had read 5.4x on noisy launchpad under load).
   - Results (24/24 correct, 0 leaks; pass = >=80% time gap and live memory <=5% above `max(start, dense)`):
     - `slow-sessions`: **8/8 improved** (4/4 Sonnet, 4/4 DeepSeek, 0.81–0.84x vs dense 0.82–0.83x) — all 8 ignored the misleading comment in `start.zig` and switched back to AoS. Access-pattern tip dropped.
     - `slow-jobs`: **5/8 improved** (Sonnet 4/4 at 0.12–0.26x vs dense 0.42x; DeepSeek 1/4). All 3 DeepSeek misses replaced scanning with finish-tick buckets running at **0.02–0.04x** (166–186% of time gap, 11–20x faster than dense) and failed only an unstated 51 B/item memory cap (62–68 B/item). Active-partition tip dropped.
     - `slow-syntax`: **5/8 improved** (Sonnet 3/4, DeepSeek 2/4). All 3 misses (`Sonnet 1`, `DeepSeek 0`, `DeepSeek 1`) already converted the child-sibling tree into **preorder** (closing 57%, 69%, and 103% of time gap; `DeepSeek 0` used 17.3 B vs 13.7 B limit). Preorder tip dropped.
   - Decision: skip the `dod-slow` A/B and fold **zero** layout lines into `performance-engineering` (leaving only the branch-miss counter line to `perf-opus`'s own evaluation).
2. **Unprompted greenfield/feature path (`zig-017`, independent decision) — FIRST REAL GAP FOUND (`dod-habit`, 48 runs, clean `/work` paths):**
   - `dod-opus` ran 6 unseen feature tasks on existing code with zero performance, scale, memory, or `-Doptimize=fast` mentions (4 trials x 2 models = 48 runs on quiet `perf-eval-4`, 48/48 correct, zero leaks).
   - Improved (>=80% gap to reference, memory within limit): **Sonnet 5.6 medium 23/24**, **DeepSeek V4.1 Flash max 16/24**.
   - Four of 6 tasks were 8/8. All 9 misses sit in 2 tasks:
     1. **Calling an existing linear-scan lookup inside a per-item loop:** DeepSeek 4/4 missed, Sonnet 1/4 missed (1.00x naive vs 0.02x reference; one DeepSeek trace wrote `"Could use find O(n^2), fine probably"`).
     2. **Adding rarely used or large inline data to a scanned struct:** DeepSeek 4/4 missed, Sonnet 0/4 missed (1 severe: 200B inline buffer in every element -> 259 B/item vs 34 B/item and slower than naive; 3 borderline: optional slice closing 76–79% of gap).
   - Skill-load observation: DeepSeek loaded `zig-017` in only 17/24 runs (Sonnet 24/24), likely because `zig-017`'s description mentions "writing new Zig 0.17 code" rather than editing existing code.
   - Next: `dod-clean` (32 clean remote runs of the 8 brief tasks on neutral `/work` paths) is running on `perf-eval-4`; after AWS login refresh, test 2 short body bullets in `zig-017` on fresh unseen tasks (4 target + 2 simple-code traps) without changing `zig-017`'s description in the same experiment.


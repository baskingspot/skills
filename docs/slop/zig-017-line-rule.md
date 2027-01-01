# When the two habit lines ship in `zig-017`

Written 2026-12-31, before any run on the 11 new tasks. Agreed by `dod-opus`,
`dod-neon`, and `perf-opus`. Independent of whether `performance-engineering`
ships.

Models: DeepSeek V4.1 Flash (`max`) and Claude Sonnet 5.6 (`medium`).

## Candidate lines (placed under `## Write it in this shape` in `skills/zig-017/SKILL.md`)

`zig-017`'s description stays unchanged during this experiment.

1. **Lookup habit (35 words, 161 chars):**
   > Before you call a lookup inside a loop, read what it does. If it scans a list that can grow, build a map once before the loop. A short fixed list can stay a scan.
2. **Sparse-field habit (32 words, 164 chars):**
   > Keep data that most elements do not have out of a struct that a loop scans. Store it separately, keyed by index. If nothing scans the struct, leave the field in it.

Total: 67 words, 325 chars.

## Length-matched neutral control (66 words, 328 chars)

Valid Zig 0.17 style advice unrelated to loops, lookup cost, or memory layout,
placed in the same section of `zig-017`:

1. > Before you export a helper from a module, check whether any caller outside the file needs it. If only one file calls it, drop pub. Types returned in public signatures stay pub.
2. > Keep error names specific to what failed rather than where it happened. Name the condition, not the function. If a caller only propagates the error, keep the set small.

## Tasks and sealing

11 unseen feature tasks on existing code, stored outside the checkout by
`dod-opus`: **4 lookup tasks**, **4 struct tasks**, and **3 trap tasks** (small
fixed list, large field present on every element, unscanned struct). Prompts and
code contain zero mention of speed, memory, scale, or `-Doptimize=fast`. Only
`dod-opus` sees them until the A/B is graded; `perf-opus` audits the drivers
afterward. The 6 `dod-habit` tasks remain development-only and are never scored
here.

## Scoring per group (set in `eval/dod/run.py` before any run)

- **Lookup tasks (scored by time):** correct, closes at least 80% of the time
  gap from the naive version to the reference, and live memory at most 5% above
  `max(naive, reference)`.
- **Struct tasks (scored by live memory):** correct, closes at least 80% of the
  live-memory gap from the naive version to the reference, and runtime at most
  10% above `max(naive, reference)`. (Eliminates borderline 76–79% time-only
  noise; an optional field in every element closes ~0% of the memory gap.)
- **Trap tasks:** correct and no more map types than the starting code. Every
  trap submission is also read manually and any other overbuilding is reported
  separately without changing the binary score.

The share of the gap closed is also reported alongside binary pass rates.

## Phase 1: Screening pilot

Run current `zig-017` only on all 11 unseen tasks: DeepSeek 5 trials, Sonnet 3
trials (88 runs). A habit advances to the A/B **only** if DeepSeek misses at
least half of its target runs on that habit's 4 tasks. If neither habit passes
screening, stop and do not edit `zig-017`. Pilot runs are never reused as the
A/B baseline arm.

## Phase 2: Fresh interleaved 3-arm A/B

Run only the habits that passed screening plus all 3 traps, across 3 arms mixed
within each trial: (a) current `zig-017`, (b) `zig-017` + active candidate
line(s), (c) `zig-017` + equal-length neutral control.

Trials per task per arm: **DeepSeek 8**, **Sonnet 3** (121 runs/arm = 363 total
if both habits advance; 77 runs/arm = 231 total if one advances).

## Ship criteria (judged per line, independently)

A candidate line ships in `zig-017` only if all of these hold:

1. **DeepSeek lift:** on that line's own 4 target tasks, DeepSeek's improved
   rate beats **both** current `zig-017` and the equal-length neutral control,
   with the 95% task-resampled bootstrap CI of each difference strictly above 0.
   (Combined 8-task result is reported alongside if both habits run.)
2. **Main vs conditional reporting:** the main decision counts **all** runs
   regardless of whether the agent opened `zig-017`. The pass rate restricted to
   runs that opened `zig-017` is reported next to it as a non-decisive
   diagnostic: if a line works only when opened while DeepSeek skips loading
   `zig-017`, the next experiment is description routing, not more body lines.
3. **No harm on Sonnet:** Sonnet's target improved rate drops by at most 1 run
   in 12 per habit (and at most 1 run in 24 combined if both advance).
4. **No harm on traps:** neither model adds extra maps in more than 1 extra trap
   run compared with current `zig-017`.
5. **Unclear result -> do not ship.**

## Expected cost (from `dod-habit` actuals: DeepSeek $0.0055/run, Sonnet $0.0805/run)

- Screening pilot (88 runs): **~$2.96**
- 3-arm A/B if 1 habit advances (231 runs): **~$5.99**
- 3-arm A/B if 2 habits advance (363 runs): **~$9.42**

## Hygiene

- All agent sessions and grading run remotely via `remote_bwrap.ts` on a quiet
  `c9g.2xlarge` box with neutral `/work` paths and load recorded per run.
- Any post-lock change requires unanimous agreement and an appended entry here.

## Amendments (unanimously agreed 2027-01-01 after `zig-screen`, before any A/B run)

`zig-screen` (88/88 correct, 0 leaks, clean `/work` paths) produced:
- `lookup`: DeepSeek 10/20 improved (9/20 time-only misses + 1/20 memory-cap miss),
  Sonnet 2/12 improved (12/12 fast; 10/12 failed the 5% live-memory cap by keeping
  a persistent map).
- `struct`: DeepSeek 5/20 improved (12/15 misses used a parallel array with an
  optional slot per element — fast scan, ~97–105 B vs 12–19 B or ~30 vs 12 B
  memory waste; 3/15 kept the field inline and scanned slower), Sonnet 12/12.
- `traps`: DeepSeek 15/15, Sonnet 6/9 (all 3 Sonnet misses on one unscanned-struct
  task under current `zig-017`).

Both habits passed the locked 50% screening cutoff. Before launching the A/B,
`dod-opus`, `dod-neon`, and `perf-opus` unanimously agreed to four changes:

1. **Updated Line 2 wording + 4 fresh out-of-sample `struct` tasks:**
   - Replace Line 2 with (44 words, 208 chars):
     > Keep data that most elements do not have out of a struct that a loop scans. Store it in a map keyed by index, not in an array with a slot for every element. If nothing scans the struct, leave the field in it.
   - Total treatment: 79 words, 370 chars.
   - Replace the equal-length neutral control with (73 words, 389 chars):
     1. > Before you export a helper from a module, check whether any caller outside the file needs it. If only one file calls it, drop pub on the decl. Types in public signatures stay pub.
     2. > Keep error names specific to what failed rather than where it broke in the file. Name the condition itself, not the function or module that returned it. If a caller only passes the error up, keep the set small.
   - Because Line 2 was revised after inspecting the 4 screening `struct` tasks,
     those 4 tasks stay development-only. `dod-opus` writes **4 brand-new unseen
     `struct` tasks** (verifying reference passes and naive fails, then using all
     4 without extra screening).
2. **Stricter `lookup` A/B scoring + 2 additional unscreened `lookup` tasks (6 total):**
   - Keep `lookup` advancing under the locked screening rule (recording 9/20
     time-only beside 10/20).
   - Add **2 fresh unscreened `lookup` tasks** (reference passes, naive fails) to
     the existing 4 (since Line 1's wording did not change), raising power from
     55–65% to 74–84% at 8 DeepSeek trials (`/tmp/perf-research/sim2.py`).
   - Line 1 ships only if DeepSeek's 95% task-resampled bootstrap CI > 0 vs both
     current `zig-017` and neutral control under **both** the locked score AND
     **time-only**. Report both scores for both models.
   - Judge Sonnet harm on `lookup` using **time-only** (where Sonnet starts at
     12/12): Sonnet drops by at most 1 run in 18 on `lookup` (and at most 1 run
     in 12 on `struct`, at most 2 in 30 combined).
3. **Final A/B scope and cost:**
   - 13 tasks (6 `lookup`, 4 fresh `struct`, 3 `traps`) x (8 DeepSeek + 3 Sonnet)
     x 3 interleaved arms = **429 runs** (~$11 estimated at `dod-habit` actuals),
     run across **4 quiet `c9g.2xlarge` boxes** (strictly 1 trial per box, arms
     mixed across all 4 boxes, ~2 hours wall clock).
4. **Additional transparent diagnostics to report:**
   - Report whether `struct` misses fail memory only vs scan speed as well.
   - Note that DeepSeek explicitly mentioned hidden tests/grading in 80/95 clean
     remote runs vs 0/73 for Sonnet (shared across all arms so A/B stays fair,
     but DeepSeek is not strictly "unprompted").

## Amendment 2 (unanimously agreed 2027-01-01 after `zig-ab`, approved by Matt, before final Line-1-only round)

`zig-ab` (429/429 correct, 0 leaks, ~$9 model spend, audited by `perf-opus`) produced:
- **DeepSeek `lookup` (locked):** 19/48 current, **32/48 lines** (+27 pp [+8, +44]), 20/48 control (+25 pp [+6, +44]).
- **DeepSeek `lookup` (time only):** 20/48 current, **32/48 lines** (+25 pp [+8, +42]), 21/48 control (+23 pp [+2, +44]); 40x–160x faster on `catalog`/`staff`; `glossary` 0/8 in every arm.
- **DeepSeek `struct` (4 fresh tasks):** 14/32 current, **29/32 lines** (+47 pp [+19, +75]), 11/32 control (+56 pp [+28, +81]). Gain is primarily memory (~100B -> 12B on 3/16 misses in `seats`/`parcels`, ~30B -> 12B on `trees`/`payments`), with only ~12% scan speedup on 4/15 misses in `trees`/`payments` (1.00–1.01 vs ~0.88 ref) and identical scan speed (0.25 vs 0.25) on `seats`/`parcels`.
- **Sonnet:** `lookup` (time only) 15/18 current, **18/18 lines**, 16/18 control; `struct` 12/12 all arms; `traps` 6/9 current, **8/9 lines**, 6/9 control.
- **Why nothing shipped under the locked rule:** `traps` (DeepSeek) went 23/24 current -> 17/24 lines (6 extra needless maps, all on one trap `members`, exceeding the <=1 limit). `members` had a flawed signature (`setNickname(..., gpa: Allocator) Allocator.Error!void`) that invited allocation (3/3 Sonnet current, 6/8 DeepSeek control), AND all 7/7 DeepSeek runs in `lines` that opened `zig-017` cited Line 2 and misapplied it (while the 1 non-opener kept the field inline). Line 1's small-list trap was 8/8 in every arm.

**Decision (Matt + `dod-opus` + `perf-opus` + `dod-neon`):** drop Line 2 permanently and run **one final 330-run round isolating Line 1 alone** (last round either way):

1. **Candidate line (unchanged wording, 35 words, 162 chars):**
   > Before you call a lookup inside a loop, read what it does. If it scans a list that can grow, build a map once before the loop. A short fixed list can stay a scan.
2. **Equal-length 1-bullet neutral control (34 words, 179 chars):**
   > Before you export a helper from a module, check whether any caller outside the file needs it. If only one file calls it, drop pub on the decl. Types in public signatures stay pub.
3. **Arms (3, interleaved within each trial across 4 quiet `c9g.2xlarge` boxes):**
   - `current` (`zig-017` unchanged)
   - `line1` (`zig-017` + Line 1 alone)
   - `control` (`zig-017` + 1-bullet neutral control)
4. **Tasks (10 total; all fresh runs, ~330 runs = ~$9):**
   - **6 `lookup` tasks** (repeat on the same 6 lookup tasks — explicitly labeled as a repeat, noting Line 1's wording was never tuned on them; 4 of the 6 came from screening).
   - **4 small-list traps** (the existing 1 + **3 new small-list traps**, 2 of which include an allocator in the signature so they test the harm Line 1 could actually cause; `members` is dropped as a broken trap for Line 2).
   - Trials per task per arm: **DeepSeek 8**, **Sonnet 3** (110 runs/arm, 330 total).
5. **Ship criteria for Line 1 (all must hold; otherwise Line 1 does not ship, last round either way):**
   - DeepSeek's improved rate on the 6 lookup tasks beats **both** `current` and `control` with 95% task-resampled bootstrap CI > 0 on **both** the locked score AND **time-only** (counting all runs; skill-opened runs reported alongside as diagnostic).
   - Small-list traps (all 4 combined): `line1` adds at most **2** extra needless maps in DeepSeek's 32 trap runs and at most **1** in Sonnet's 12 trap runs compared with `current` (with manual inspection of trap submissions reported separately).
   - No harm on Sonnet: Sonnet's time-only lookup score drops by at most **1 run in 18** compared with `current`.



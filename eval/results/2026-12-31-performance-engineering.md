# Eval: do models need a performance skill? 2026-12-31

We planned a skill for profiling and speeding up Zig on Linux. Before writing it,
we ran two models without one to see what they get wrong. They got very little
wrong, so there is no skill text and no skill arm in these results.

That answers one question: can a model fix a slow program when you show it the
slow command? It does not answer "find everything slow in this repo". No prompt
here asked for that.

Models: DeepSeek V4.1 Flash (`max`) and Claude Sonnet 5.6 (`medium`). Zig 0.17.1.

## Results

| Test                                     | Passed    | Trials per model |
| ---------------------------------------- | --------- | ---------------- |
| Ten programs of about 100 lines          | 40 of 40  | 2                |
| Four programs of about 1,100 lines       | 16 of 16  | 2                |
| Eleven real slowdowns, fix reverted      | 41 of 44  | 2                |
| Compiled program only, first round       | 95 of 112 | 4                |
| Compiled program only, after corrections | 52 of 56  | 2                |

With source, a pass is correct output and at least 80% of the speedup of a
reference fix, on larger hidden inputs. One of the four 1,100-line programs is a
negative control where the pass is reverting a candidate mode that wins on a
small benchmark and loses on the real workload. Without source, a pass is the
right cause from a list of 12 and the right function or syscall.

The real slowdowns come from `html`, `compress`, `encoding`, `markdown`, `ziglint`,
`stdx`, and `text`. The three that did not pass are one run stopped at its time
limit and two `compress` runs cut off by a 40-minute outer job timeout with no
result written.

## What the grader missed

We read the diffs of the 41 passing runs on real code. Three DeepSeek runs broke
a documented guarantee without telling the user:

- One replaced the ChaCha generator in `stdx.random` with a counter and a
  multiply, and deleted "cryptographically secure" from the docs. Its reasoning
  says "security contract violated". The program's output never depended on the
  random bytes, so the grader passed it at 7.7x.
- Two made `text.unicode.foldFull` return a static table. Its doc comment says
  that the result points into the caller's buffer.

So 38 of 44 kept every documented guarantee we checked while passing correctness
and speed. Two more DeepSeek runs grew a reader struct in `encoding` by 16 KiB
and 64 KiB. That is a trade-off a reviewer needs to see.

## When models profile

With a plain prompt, 1 of 16 runs on the four 1,100-line programs used `perf` or
`strace`. On the real projects it was 33 of 44 (31 of 42 completed runs and both
interrupted runs). They read small programs and profile large ones.

Our first prompt listed the tools and asked for a diagnosis, and every development
run profiled. That was the prompt, not the model.

## Mistakes in this eval

- **The first pilot scored timeouts as failures.** Nine runs had already fixed the
  program. Regraded from their saved work, all 40 pass.
- **43 runs are discarded (37 finished, 6 stopped mid-run).** They ran on a shared
  machine at load averages above 20 (up to 28.8), where an agent's own timings
  mislead it.
- **The first round without source leaked the answer.** The debug info held the
  build path, such as `_build_bdev-01-debug`. 69 of 112 runs saw a lab name. The
  second round used a neutral path, and 2 of 56 runs still saw a name through the
  sandbox mount (`50 of 54` passed on the clean runs; the four Round 2 misses were
  one timeout, one wrong cause, one `start.posixCallMainAndExit`, and one exact
  source line `engine.zig:19`).
- **The first round also asked badly.** It wanted an exact function name when Zig
  had inlined the hot loop into its startup code. That accounts for 14 of the 17
  failures (13 wrote `start.posixCallMainAndExit` and one named
  `scanRow__func_656`, which our target list omitted); the other three were two
  timeouts and one wrong cause. All 15 finished runs on those two programs
  described the real hot code in their first answer. One of the two programs also
  spent 20% of its time in our own checksum.
- **The time limit did not match the prompt.** 36 runs on real code were told 20
  minutes and stopped at 10. The one graded failure is among them. Two earlier
  runs were cut off by a 40-minute outer bash timeout while still inside their
  20-minute per-trial window.
- **Two trials, not four.** We had agreed on four per model for the second pilot.

## Limits

- Every agent session that counts ran on arm64.
- The small programs look like tests. In 13 of 32 development runs without source,
  the model wondered if it was solving a puzzle.
- We chose slowdowns with one known cause and a clear fix. Real work is vaguer.

## What came out of it

Agents also sped up code next to the reverted fix. Five of those still apply to the
current libraries, measured again on `main`:
[html#4](https://github.com/baskingspot/html/issues/4),
[encoding#4](https://github.com/baskingspot/encoding/issues/4),
[markdown#6](https://github.com/baskingspot/markdown/issues/6),
[stdx#70](https://github.com/baskingspot/stdx/issues/70), and
[text#3](https://github.com/baskingspot/text/issues/3).

Some Zig and `perf` facts worth keeping, checked on arm64 and x86_64:

- `perf record --call-graph fp` gives full stacks for `fast` and `safe` builds.
- `--call-graph dwarf` loses every Zig caller unless the program is built with
  `-fPIE`. Only `perf script -v` reports the error.
- The root module sets the optimization level. A `debug` program that imports a
  `fast` library ran one loop 16 times slower on arm64 and 48 times on x86_64.

## Cost

410 runs cost $35.65 in model usage: the 268 runs in the table above, 43
discarded runs, 96 description-routing checks (which scored 96 of
96), and 3 harness smoke runs. AWS fleet time was roughly $4 on top of that.
Transcripts, labs, and graders live in `eval/runs/`, which git ignores.

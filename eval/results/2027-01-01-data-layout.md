# Eval: does Zig need a data layout skill? 2027-01-01

We planned a data-oriented design skill from Mike Acton's and Andrew Kelley's
talks. We ran the models without it first, found two habits worth fixing in one
of them, and tested a line for each. Neither line passed the rule we had set, so
`zig-017` did not change and there is no new skill.

Models: DeepSeek V4.1 Flash (`max`) and Claude Sonnet 5.6 (`medium`). Zig 0.17.1.
Every run had `zig-017` installed. All 1,059 graded submissions are correct, and
the scores below are about speed and memory.

## Without a skill

| Round                                                            | Runs | What came back                                                   |
| ---------------------------------------------------------------- | ---- | ---------------------------------------------------------------- |
| Layout tasks, prompts that state large counts or memory pressure | 108  | Most match or beat our references. The paths leaked, see below   |
| The same kind of prompts, neutral paths                          | 32   | The same picture, at two trials per task                         |
| "This is slow", starting from a model's own slow code            | 24   | 18 pass. The 6 misses were not mistakes that our layout tips fix |
| Feature requests that never mention speed                        | 48   | Sonnet 23 of 24, DeepSeek 16 of 24                               |

In the clean runs the models already reach for `MultiArrayList`, active lists, side
tables, typed indexes, and a tag with a payload, and they mostly leave whole
records together when that is right. That was the planned skill.

The last row is the gap. DeepSeek did two things that Sonnet mostly did not:

- It called a lookup that scans a list once per item, inside a loop.
- It gave data that few elements have a slot in every element.

On eleven new tasks it did so again: 10 of 20 lookup runs and 5 of 20 struct runs
passed.

## With two lines in `zig-017`

Three arms: the current skill, the skill with the two lines, and the skill with
two unrelated lines of about the same length. DeepSeek ran 8 trials per task and
Sonnet 3, 429 runs in all.

> Before you call a lookup inside a loop, read what it does. If it scans a list
> that can grow, build a map once before the loop. A short fixed list can stay a
> scan.

> Keep data that most elements do not have out of a struct that a loop scans.
> Store it in a map keyed by index, not in an array with a slot for every element.
> If nothing scans the struct, leave the field in it.

| DeepSeek runs that pass     | Current  | Two lines | Unrelated lines |
| --------------------------- | -------- | --------- | --------------- |
| Lookup, 6 tasks             | 19 of 48 | 32 of 48  | 20 of 48        |
| Struct, 4 new tasks         | 14 of 32 | 29 of 32  | 11 of 32        |
| The simple version is right | 23 of 24 | 17 of 24  | 18 of 24        |

Both gains were clear against both other arms. The rule also allowed one extra
needless map on the last row, and the lines added six, all on one task. All seven
runs with a needless map cited the second line, and one quoted its last sentence
while ignoring it. We dropped that line. Its gain was mostly memory: DeepSeek
usually keeps such data out of the scanned struct already.

## With the lookup line alone

330 runs, the same six lookup tasks, and four where a short fixed list should stay
a scan. We agreed beforehand that this was the last round.

| DeepSeek, lookup | Current  | The line | Unrelated line | Against current  | Against unrelated |
| ---------------- | -------- | -------- | -------------- | ---------------- | ----------------- |
| Passes           | 22 of 48 | 29 of 48 | 23 of 48       | +15 pp [+2, +35] | +12 pp [0, +25]   |
| Fast enough      | 23 of 48 | 29 of 48 | 23 of 48       | +12 pp [-2, +33] | +12 pp [0, +25]   |

Brackets are 95% intervals from resampling tasks. The line ships only if all four
are above zero. One is. It did no harm: no needless map in any arm, and Sonnet was
fast enough in 18 of 18 runs, against 15 and 16.

So the line is not proven, which is different from shown not to work. Five of the
six extra fast runs come from one task, which went from 1 of 8 to 6 of 8. The other
five tasks gained one run between them. Another task is 0 of 8 in every arm, in both
rounds. In this round all eight runs with the line opened the skill and scanned
anyway.
Sonnet went from 0 of 3 to 3 of 3 on that task, which is too few runs to count.

Resampling the runs as well as the tasks widens every interval, and then all four
include zero. We did not pool the two rounds to narrow them. The arms differ, two
lines against one, and we had not agreed to it beforehand.

## Measured facts worth keeping

All on one Neoverse-V3 machine:

- Over 256 MiB of 64-byte structs, one field in sequence is 7 to 8 times faster from
  its own array. Whole records at random are about 2.4 times slower from separate
  arrays.
- A filter with a short-circuit `and` over a million random records, 20 times, took 42 ms from separate
  arrays and 6.9 ms with `&`. On a matching scan, hardware counters read 145M
  cycles and 7.3M branch misses against 26M cycles and almost none. Neither loop is
  vectorized. An `if` with the same `and` compiled to branch-free code when the loop
  ran over two slices, and kept the branch when it used an index, so read the
  assembly.
- A bare union of 24 bytes is 32 in `debug` and `safe`, where Zig adds a tag. A
  comptime size assertion needs a guard.
- `MultiArrayList` copies into a new block whenever it grows. Peak memory reached
  101 to 134 bytes per item where a plain list peaked at 78.

## Mistakes in this eval

- **The first 108 runs could read what they were.** Their working directory was
  named like `dod-eval/dod-brief/histogram`. DeepSeek mentioned it in 14 of 54
  runs. Later rounds ran under `/work`, and `run.py` now refuses to run agents
  locally.
- **An eval agent deleted other people's files.** It had no sandbox, and its
  cleanup ran `rm -rf` on every directory in `/tmp` that held a file with a common
  name. What we could trace was finished scratch, and two directories were never
  traced. That round, on a third model, was stopped and
  is not reported.
- **The first map driver fed impossible coordinates,** up to 32,768 degrees. It
  made a correct grid index look useless. We fixed the data and graded again.
- **One check read a private field** that the prompt said was the author's to
  change, and failed three good answers. We fixed the check and graded all eight
  runs of that task again.
- **The lookup score has a memory limit that is too tight.** It fails Sonnet for
  keeping a map in the type, which is a good answer. That is why the table has a
  "fast enough" row.
- **The trap that stopped the two lines was flawed.** Its function takes an
  allocator, which hints at allocating. The unrelated lines also got 6 needless
  maps in 8 runs there, and we can't explain that.

## Limits

- DeepSeek often suspects a test. Its reasoning mentions hidden tests or grading
  in 80 of the 95 runs on neutral paths that we searched. Sonnet's never does, in 73.
- DeepSeek opened `zig-017` in 507 of the 607 runs across the last three rounds. A
  line in a skill can't help a run that does not open it.
- Every task is one small module. We did not test whether a model notices a layout
  problem inside a larger change.
- The last round repeats the lookup tasks of the round before. Four of the six came
  from the eleven tasks that confirmed the habit. None of the first six feature
  requests, where we found it, was used again.

Model use cost about $35 in total and $6.58 for the last round, plus the rented
machines.

## Running it

`eval/dod/tasks/` has the layout tasks and `eval/dod/feature-tasks/` the feature
requests. Each has a prompt, a hidden driver, a plain version, and a reference.

```sh
cd eval/dod
./run.py oracle --round check --task sessions --zig "$(command -v zig)"
```

`run` needs `--remote`, the ssh control socket of a machine with Zig 0.17.1 in
`/opt/zig` and `bubblewrap` in root's Nix profile.

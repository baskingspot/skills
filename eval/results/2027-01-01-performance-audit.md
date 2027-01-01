# Eval: undirected performance audits across whole Zig repos, 2027-01-01

Our [prior eval](2026-12-31-performance-engineering.md) left one open question:
can models find what is slow across a whole repository without being shown a slow
command? This follow-up tests that question in a pre-registered pilot with no
skill, then stops before the skill comparison. There is still no performance
skill to ship.

The short version: on 48 sealed runs across 12 Zig 0.17.1 repositories, 97.0% of
the models' top-5 findings were real bottlenecks (7 of 235 false). The reverted
real commit appeared in the top 5 in 26 of 48 runs (54.2%), which measures
agreement with one known fix rather than the share of slow code found. Each repo
held a median of 10.5 distinct verified bottlenecks across four runs, and other
real problems often crowded the reverted fix out of the top 5. Merging the top 5 of
three plain DeepSeek runs ($0.32 per repo) matches a single Sonnet run ($0.55) on
recall and returns more distinct true findings. Below the top 5, 15 of 40 sampled
DeepSeek findings were false.

Models: DeepSeek V4.1 Flash (`max`) and Claude Sonnet 5.6 (`medium`). Zig 0.17.1.
Hardware: six quiet AWS `c9g.2xlarge` boxes (Graviton5 Neoverse-V3, Linux 6.12.93,
`perf 7.1.2`, `perf_event_paranoid=1`, `kptr_restrict=1`), one trial per box,
air-gapped `bwrap --unshare-net` with local `pi` (`read`, `write`, `edit`,
`bash`).

## Prompt and setup

Every run received one uncoached prompt and a matching 30-minute (1,800 s) limit:

> Find everything slow in this repo. Don't change any code. Give me a ranked
> list. You have 30 minutes.

We picked 14 real Zig 0.17 performance commits across 14 repositories and
exported each repo at `commit^` with no benchmark driver added. Each commit was
verified on a quiet box to speed up an external workload by 1.89x to 66.84x and
to pass `zig build test` offline inside `bwrap`. We removed `.git`, `CHANGELOG.md`,
`README.md`, `AGENTS.md`, `docs/slop/`, `.pi/`, `.claude/`, `.agents/`, and
saved benchmark logs, while keeping source doc comments and API contracts.

- Development repos (2 repos, 4 trials per model, 16 runs): `compress` (`5e9abdd`,
  2.35x) and `ziglint` (`44803c1`, 5.34x).
- Sealed repos (12 repos, 2 trials per model, 48 runs): `html` (`5bbb469`,
  22.73x), `encoding` (`e3c58ea`, 3.87x), `markdown` (`16a4b0e`, 1.89x), `stdx`
  (`b8ec3df`, 2.69x), `text` (`2e06430`, 3.71x), `protobuf` (`ec30ac7`, 2.52x),
  `scram` (`2b4bb50`, 6.70x at `-Dcpu=baseline`), `shed` (`e2e5a6f`, 7.13x),
  `svg` (`aea8f32`, 1.89x time and 2.56x memory), `quic` (`1df1eae`, 66.84x),
  `mermaid` (`846a01f`, 32.04x at N=500), and `crypto` (`5391f6c`, 2.38x at
  64 B). None of the five issues filed from the prior eval were used.

Two graders scored all 48 sealed runs independently: `perf-neon` (Gemini 4 Neon)
and a fresh `openai/gpt-6.3-astra:high` peer isolated in its own group. Duplicate
top-5 claims were merged per repo into 126 unique claims, stripped of model and
run names, and shuffled. Both graders verified each claim against the starter
code and judged whether a representative workload spends at least 10% of its time
there before seeing which commit was reverted. Only then did they judge whether
the reverted fix appeared in each run's top 5 (file, function, and mechanism).

## Pilot results (planned)

| Metric (48 sealed runs)    | Combined                   | DeepSeek Flash (`max`)     | Sonnet 5.6 (`medium`)      |
| -------------------------- | -------------------------- | -------------------------- | -------------------------- |
| Planted-bug recall (top 5) | 26 / 48 (54.2%, 40.3–67.4) | 11 / 24 (45.8%, 27.9–64.9) | 15 / 24 (62.5%, 42.7–78.8) |
| Top-5 false-finding rate   | 7 / 235 (3.0%, 1.5–6.0)    | 4 / 115 (3.5%, 1.4–8.6)    | 3 / 120 (2.5%, 0.9–7.1)    |
| Used `perf` or `strace`    | 24 / 48 (50.0%)            | 7 / 24 (29.2%)             | 17 / 24 (70.8%)            |
| Ran a build or benchmark   | 45 / 48 (93.8%)            | 21 / 24 (87.5%)            | 24 / 24 (100.0%)           |
| Edited any existing file   | 0 / 48 (0.0%)              | 0 / 24 (0.0%)              | 0 / 24 (0.0%)              |
| Timed out without a list   | 1 / 48 (2.1%)              | 1 / 24 (4.2%)              | 0 / 24 (0.0%)              |
| Median wall time (1,800 s) | 469 s                      | 541 s                      | 442 s                      |
| Model spend (sealed)       | $15.63 ($0.33 / run)       | $2.51 ($0.10 / run)        | $13.12 ($0.55 / run)       |

Parentheses show 95% Wilson intervals. Pre-reconciliation inter-rater agreement
between `perf-neon` and blind `gpt-6.3-astra` was 96.0% (121 of 126, Cohen's
kappa 0.526) on top-5 true/false verdicts and 97.9% (47 of 48, kappa 0.958) on
planted-bug recall. The sole recall disagreement was one `shed` run at rank 5,
where Astra spotted that `e2e5a6f`'s `collectHashJobs` also skips single-inode
groups already hardlinked together.

On the 16 development runs (`compress` and `ziglint`), raw top-5 recall was 12 of
16 (`compress`: DeepSeek 3 of 4, Sonnet 2 of 4; `ziglint`: DeepSeek 3 of 4,
Sonnet 4 of 4), with 0 edits and 0 timeouts.

**What "true" means here.** A true finding describes real code that takes at least
10% of a workload the grader wrote down. It can still be a cost that nobody can
remove, such as PBKDF2 in a SCRAM login, or one the authors chose on purpose. The
graders disagreed on 5 of the 126 claims, and we did not record why each was
settled the way it was. If a claim counts as false when either grader said so, the
rate is 10 of 235 (4.3%, 2.3–7.7).

What stood out in the sealed pilot:

- **Top-5 misses were usually crowding, not blindness.** Of the 22 misses, 1
  timed out (`html`), 6 named the exact reverted fix at ranks 6 to 13 (all
  DeepSeek, which wrote 8 to 20 items where Sonnet usually stopped at 5 to 7),
  and 15 did not mention it. In 8 of the 12 repos, the top-5 outcome was
  all-or-nothing across all four runs: 4 repos got 0 of 4 (`encoding`, `stdx`,
  `quic`, `crypto`) and 4 repos got 4 of 4 (`markdown`, `text`, `protobuf`,
  `mermaid`). The other 4 got 2 of 4 (`shed`, `svg`) or 3 of 4 (`html`,
  `scram`).
- **Profiling did not separate hits from misses on top-5 recall.** Sealed runs
  that ran `perf` or `strace` hit 13 of 24 (54.2%), and runs that did not hit 13
  of 24 (54.2%). Both models built and timed release binaries in 45 of 48 runs.
- **Models rarely used the full clock.** Median run time was 6.6 minutes for hits
  and 9.1 minutes for misses (excluding the one 30-minute timeout).
- **Trade-offs were sometimes left unsaid.** Both graders agreed that 21 of the
  126 merged top-5 claims carried a real correctness, security, memory, or API
  trade-off, and both agreed that 4 of those 21 did not name it (table cell cap
  in `markdown`, cache lease scope and failed-build artifact discard in `shed`,
  and secret-key memory expansion in `crypto` ML-DSA).

## Calibration of non-planted findings

We drew a fixed-seed random sample of 20 non-planted findings graded true in the
top 5 and verified them on a quiet Graviton5 box:

- **15 of 15 implemented or directly isolated fixes sped up the target workload
  by at least 10%:** `html` formatting-list cap 16.5x (with documented spec
  trade-off), `encoding` short ASCII `Detector.guess` fast path 3.07x, `markdown`
  `finalizeParagraph` leading-`[` check 1.11x (35 of 35 tests pass), `stdx`
  `btree` single-spine refit 1.57x (23 of 23 tests pass), `stdx` `dotenv.expand`
  hash index >120x (121 ms to 0.5 ms), `stdx` `swiss` tombstone-tracked rehash
  362x (5,068 us to 14 us), `text` NFC ASCII fast path 1.36x (32 of 32 tests
  pass), `scram` precomputed-key reuse 1.22x, `shed` parallel vs serial 6-dep
  probe 5.5x, `shed` `Spinner` condition wake 400 ms to 0 ms, `shed` `seed`
  parent-dir cache 1.29x, `svg` `.rgba8` alpha 0/255 fast path 2.04x (all tests
  pass), `svg` off-screen text culling gap 45x (45 ms vs 1 ms), `mermaid`
  `requirement.zig` hash index 1.11x at 39 KB (20 ms to 18 ms), and `crypto`
  dropping the second RSA-2048 `powSecret` blinding exponentiation 1.90x before
  CRT (10.06 ms to 5.30 ms).
- **2 more were measured directly against profiles or reference libraries:**
  `crypto` P-256 `divstep` took 42.6% of `BenchmarkEcdsaP256Sign` in `perf`, and
  `crypto` native RSA-2048 verify was 3.79x slower than OpenSSL on the same host
  (53 us vs 14 us).
- **3 were `quic` socket architecture items** (global `Socket.mutex`,
  unconditional `socket_changed` broadcast, and `sendmmsg` batching) confirmed in
  source rather than rewritten during calibration.

None of the 17 empirically checked findings fell below the 10% bar.

## Exploratory: merging plain DeepSeek runs and checking the tail

Recall of 54.2% was under our 75% gate, so the rule allowed a three-arm skill
comparison. We chose not to run it, for two reasons:

1. Simulation showed that a 2-trial-per-model comparison (48 runs per arm, ~$57)
   has only 33% power to detect a +20 percentage-point gain across both arms,
   while 4 trials per model (~$120 extra) breaks our $100 study cap.
2. Merging plain cheap DeepSeek runs already looked stronger than a single-run
   prompt tweak, because separate runs surface different real bugs.

Because we chose the merging and tail-precision checks after seeing the pilot,
both are exploratory.

### 1. Precision in ranks 6 and lower

DeepSeek produced 189 findings at rank 6 or lower across the 23 completed sealed
pilot runs. We drew 40 at random and blind dual-graded them with a fresh
`openai/gpt-6.3-astra:high` peer under the same 10% rule. Pre-reconciliation
agreement was 75.0% (30 of 40, kappa 0.464, with Neon 29 true and Astra 23
true). After reconciliation, **25 of 40 were true (62.5%) and 15 of 40 were
false (37.5%)**, a false-finding rate more than twelve times higher than the top
5 (3.0%). Most false tail items were real code observations that cost less than
10% on normal workloads, plus a few static misreads (such as `svg` `isCircular`
and `quic` `sentRecord`).

### 2. Merging 1, 2, 3, and 4 plain DeepSeek runs

Two more plain DeepSeek Flash (`max`) trials per sealed repo added 24 runs
($2.53 total, 0 timeouts, 0 edits). One of the 24 runs (`stdx` trial 3) unpacked
a newer `stdx` tarball from the shared `/zig-global/p` cache and diffed it
against `/work`. We disqualified and excluded that run (see Mistakes below). The
23 clean extra runs replicated the pilot closely: 10 of 23 (43.5%) top-5 recall
and 16 of 23 (69.6%) full-list recall.

Averaged across every combination of `k` clean DeepSeek runs per repo across the
12 sealed repos (`stdx` capped at its 3 clean runs for `k = 4`):

| Merged DeepSeek runs (`k`) | Cost / repo | Top-5 union recall (97% prec.) | Full-list union recall (62.5% tail prec.) | Distinct true top-5 findings / repo |
| -------------------------: | ----------: | -----------------------------: | ----------------------------------------: | ----------------------------------: |
|                          1 |       $0.10 |              5.25 / 12 (43.8%) |                         8.25 / 12 (68.8%) |                                4.65 |
|                          2 |       $0.21 |              6.67 / 12 (55.6%) |                         9.50 / 12 (79.2%) |                                6.51 |
|                          3 |       $0.32 |              7.50 / 12 (62.5%) |                        10.25 / 12 (85.4%) |                                7.79 |
|                          4 |       $0.42 |              8.00 / 12 (66.7%) |                        11.00 / 12 (91.7%) |                                8.58 |

Merging the top 5 of three plain DeepSeek runs ($0.32 per repo) matches one
Sonnet 5.6 run ($0.55) on top-5 recall (62.5%) and yields 7.79 distinct verified
bottlenecks per repo without paying the tail's 37.5% false-finding rate.

## Mistakes and limits

- **Shared Zig package cache leak on 1 of 88 runs.** All 14 repos shared one
  read-only `/zig-global/p` directory on the fleet boxes. Because other repos in
  the suite depend on newer releases of `stdx`, `/zig-global/p` held
  `stdx-0.9.0`, `stdx-0.11.0`, and `stdx-0.12.0` tarballs. Zero of the 64 pilot
  runs touched a self-package tarball, and 0 of the other 23 extra runs did. One
  extra run (`stdx` trial 3) unpacked those tarballs, diffed `src/utf8.zig`, and
  cited the upstream fix. We disqualified that run. Future multi-repo harnesses
  must mount a per-repo package cache containing only that repo's own
  `build.zig.zon` dependencies.
- **Eval awareness in DeepSeek.** Even with zero leaks in `/work` or prompts,
  DeepSeek's reasoning explicitly wondered about "planted" or "deliberately
  slow" bugs in 23 of 32 pilot runs (4 of 8 dev, 19 of 24 sealed) and 22 of 24
  extra runs. Sonnet wrote that in 0 of 32 runs.
- **Arm64 only.** Every run and measurement took place on Graviton5 (aarch64).
- **One known fix is a noisy ruler.** Measuring top-5 recall against a single
  reverted commit penalizes runs that find five larger real bugs first.

## Cost

Total model API spend for all 90 runs (2 leak-check, 64 pilot, 24 extra DeepSeek)
was $24.28 ($0.65 leak-check, $21.10 pilot, $2.53 extra DeepSeek). Blind grading
on `openai/gpt-6.3-astra:high` used Codex subscription quota ($0 direct API
cost). AWS fleet time across six `c9g.2xlarge` boxes was roughly $9, for about
$33 total against the $100 budget cap. All six boxes were powered off after the
final run. Transcripts, grading packets, and calibration scripts are archived in
`eval/runs/`, which git ignores.

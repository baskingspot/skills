#!/usr/bin/env python3
"""Run agents on small Zig tasks, then grade what they wrote.

`run` starts one headless pi session per cell, with only the arm's skills. Its
tools work in a sandbox on another machine. `oracle` grades the two references
as if agents wrote them. `grade` compiles each submission against the hidden
driver and times it next to those references. `report` prints the table.

Each machine does one thing at a time, because runtime is a measurement and
because agents time their own code.
"""

import argparse
import hashlib
import json
import os
import re
import shlex
import shutil
import statistics
import subprocess
import sys
import time
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path
from queue import Queue

HERE = Path(__file__).resolve().parent
TASKS = HERE / "tasks"
RUNS = HERE.parent / "runs"
# Named outright, because tempfile falls back to another disk when /tmp is full.
SCRATCH = Path.home() / ".cache/dod-eval"
TIMEOUT_S = 1800

SUFFIX = """
This directory is a Zig 0.17.1 project. `zig` is on PATH and only `std` is available. Keep the public declarations as given. The fields and everything private are yours. Write tests, and finish with `zig build test` passing.
"""
# Left out of tasks that must not mention speed at all.
FAST = " Production builds use `-Doptimize=fast`.\n"

BUILD = """const std = @import("std");

pub fn build(b: *std.Build) void {
    const mod = b.addModule("root", .{
        .root_source_file = b.path("src/root.zig"),
        .target = b.standardTargetOptions(.{}),
        .optimize = b.standardOptimizeOption(.{}),
    });
    const tests = b.addTest(.{ .root_module = mod });
    b.step("test", "Run the tests").dependOn(&b.addRunArtifact(tests).step);
}
"""

# What a submission reaches for. Only a hint: the measurements are the result.
SIGNALS = {
    "mal": r"MultiArrayList",
    "typed_index": r"enum\s*\(u(?:16|32)\)\s*\{[^}]*\b_\b",
    "per_node_alloc": r"\.create\(",
    "bit_set": r"bit_set|BitSet",
    "side_map": r"hash_map|HashMap",
}


def environment(zig: Path, work: Path) -> dict[str, str]:
    env = dict(os.environ)
    env["PATH"] = f"{zig.parent}:{env['PATH']}"
    env["ZIG_LOCAL_CACHE_DIR"] = str(work / "zig-local")
    env["ZIG_GLOBAL_CACHE_DIR"] = str(work / "zig-global")
    env["ZIG_LOCAL_PKG_DIR"] = str(work / "zig-pkg")
    return env


class Box:
    """A quiet machine to run on, over a shared ssh connection.

    The model loop and the keys stay here. remote_bwrap.ts sends the agent's
    tools to the box, into a sandbox without a network.
    """

    zig = "/opt/zig/zig"

    def __init__(self, sock: str) -> None:
        self.sock = sock

    def ssh(
        self, command: str, timeout: int = 300, **kwargs
    ) -> subprocess.CompletedProcess:
        ssh = ["ssh", "-o", f"ControlPath={self.sock}", "-o", "ControlMaster=no"]
        ssh += ["-o", "BatchMode=yes", "root@dummy", command]
        return subprocess.run(
            ssh, capture_output=True, timeout=timeout, check=False, **kwargs
        )

    def must(self, command: str, **kwargs) -> bytes:
        done = self.ssh(command, **kwargs)
        if done.returncode != 0:
            raise RuntimeError(f"{command[:80]}: {done.stderr.decode()[-400:]}")
        return done.stdout

    def send(self, local: Path, remote: str) -> None:
        packed = subprocess.run(
            ["tar", "-C", str(local), "-cf", "-", "."], capture_output=True, check=True
        ).stdout
        self.must(
            f"mkdir -p {remote} && tar -C {remote} --no-same-owner -xf -", input=packed
        )

    def fetch(self, remote: str, local: Path) -> None:
        packed = self.must(f"tar -C {remote} -cf - .")
        local.mkdir(parents=True, exist_ok=True)
        subprocess.run(["tar", "-C", str(local), "-xf", "-"], input=packed, check=True)

    def load(self) -> float:
        return float(self.must("cat /proc/loadavg").split()[0])


def slug(model: str) -> str:
    return re.sub(r"[^a-z0-9.]+", "-", model.rsplit("/", 1)[-1].lower())


def run_cell(
    args: argparse.Namespace, cell: tuple[str, str, str, int], sock: str
) -> str:
    task, arm, model, rep = cell
    name = f"{task}/{arm}/{slug(model)}/{rep}"
    out = RUNS / args.round / name
    if (out / "run.json").exists():
        return f"{name}: already done"
    work = SCRATCH / args.round / name
    shutil.rmtree(work, ignore_errors=True)
    project = work / "project"
    (project / "src").mkdir(parents=True)
    # A task with a start.zig is a change to existing code.
    start = args.tasks / task / "start.zig"
    (project / "src/root.zig").write_text(start.read_text() if start.exists() else "")
    (project / "build.zig").write_text(BUILD)
    subprocess.run(["git", "init", "-q", str(project)], check=True)
    skills = SCRATCH / args.round / "skills" / arm
    box = Box(sock)
    # Inside the project, so the path the model is told exists on the box.
    skills = Path(shutil.copytree(skills, project / ".agents/skills"))

    command = [
        "pi",
        "-p",
        "--mode",
        "json",
        "--no-session",
        "--no-extensions",
        "--no-mcp",
    ]
    command += ["--no-context-files", "--no-skills", "--no-prompt-templates"]
    command += ["--tools", "read,bash,edit,write", "--model", model]
    for skill in sorted(skills.iterdir()):
        command += ["--skill", str(skill)]
    # Nothing the agent can see may say what this is. Agents read the folder
    # names, and one decided from "dod-eval" what the answer should be.
    trial = f"/dev/shm/{hashlib.sha256(name.encode()).hexdigest()[:12]}"
    box.must(f"rm -rf {trial} && mkdir -p {trial}/tmp {trial}/zig-global")
    box.send(project, f"{trial}/work")
    box.must(f"chown -R 1001:100 {trial}")
    command += ["-e", str(HERE / "remote_bwrap.ts")]
    command += ["--remote-sock", box.sock, "--remote-dir", trial]
    text = (args.tasks / task / f"{args.prompt}.md").read_text() + SUFFIX
    command.append(text if args.tasks != TASKS else text.rstrip() + FAST)

    out.mkdir(parents=True, exist_ok=True)
    load = box.load()
    began = time.monotonic()
    with (
        (out / "session.jsonl").open("w") as log,
        (out / "stderr.txt").open("w") as err,
    ):
        try:
            code = subprocess.run(
                command,
                cwd=project,
                env=environment(args.zig, work),
                stdin=subprocess.DEVNULL,
                stdout=log,
                stderr=err,
                timeout=TIMEOUT_S,
                check=False,
            ).returncode
        except subprocess.TimeoutExpired:
            code = -1
    seconds = round(time.monotonic() - began)
    load_end = box.load()
    shutil.rmtree(out / "src", ignore_errors=True)
    box.ssh("pkill -9 -u 1001")
    box.fetch(f"{trial}/work/src", out / "src")
    box.must(f"rm -rf {trial}")
    record: dict[str, object] = {
        "task": task,
        "arm": arm,
        "model": model,
        "rep": rep,
        "prompt": args.prompt,
    }
    record |= {"load_start": load, "load_end": load_end}
    record |= {"exit": code, "seconds": seconds} | transcript(out / "session.jsonl")
    (out / "run.json").write_text(json.dumps(record, indent=1))
    shutil.rmtree(work, ignore_errors=True)
    return f"{name}: exit {code}, {seconds}s, ${record['cost']}"


def transcript(path: Path) -> dict[str, object]:
    """Cost, the skill files read, and whether the hidden files were seen."""
    cost = 0.0
    read: set[str] = set()
    calls = 0
    leaked = False
    for line in path.read_text().splitlines():
        event = json.loads(line)
        if event.get("type") != "message_end":
            continue
        message = event["message"]
        if message.get("role") != "assistant":
            continue
        cost += message.get("usage", {}).get("cost", {}).get("total", 0)
        for part in message.get("content", []):
            if part.get("type") != "toolCall":
                continue
            calls += 1
            text = json.dumps(part.get("arguments", {}))
            leaked |= "skills/eval" in text or "/hidden" in text or "dod-" in text
            read |= set(re.findall(r"([\w-]+/(?:references/[\w.-]+|SKILL)\.md)", text))
    return {"cost": cost, "read": sorted(read), "calls": calls, "leaked": leaked}


def gated(task: str) -> bool:
    """Tasks where the plain version is the mistake, so speed decides the pass."""
    return task.startswith("slow-") or not (HERE / "tasks" / task).exists()


MAPS = r"(?:hash_map|HashMap|StaticStringMap|EnumMap)"


def improved(bench: dict[str, dict[str, float]], measure: str = "time") -> bool:
    """Whether a submission avoided the mistake its task invites.

    Fixed before any run: at least 80% of the gap between the plain version and
    the reference. By time, in at most 5% more live memory than the larger of
    the two. By memory, in at most 10% more time than the slower of the two.
    """
    lib, start, best = bench["lib"], bench["plain"], bench["dense"]
    gap, cost, slack = ("ns", "live_per_item", 1.05)
    if measure == "memory":
        gap, cost, slack = ("live_per_item", "ns", 1.10)
    closed = start[gap] - lib[gap] >= 0.8 * (start[gap] - best[gap])
    return closed and lib[cost] <= slack * max(start[cost], best[cost])


def grade_cell(
    args: argparse.Namespace, out: Path, sock: str = ""
) -> dict[str, object]:
    record = json.loads((out / "run.json").read_text())
    record |= transcript(out / "session.jsonl")
    hidden = args.tasks / record["task"] / "hidden"
    # A stateful type in its own file is house style, so read every file.
    files = [path.read_text() for path in sorted((out / "src").rglob("*.zig"))]
    code = [
        re.split(r"^test\b", text, maxsplit=1, flags=re.MULTILINE)[0] for text in files
    ]
    record["code_lines"] = sum(
        1
        for text in code
        for line in text.splitlines()
        if line.strip() and not line.strip().startswith("//")
    )
    record["signals"] = [
        k
        for k, pattern in SIGNALS.items()
        if any(re.search(pattern, text) for text in code)
    ]
    work = SCRATCH / "grade" / hashlib.sha256(sock.encode()).hexdigest()[:12]
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(out / "src", work / "lib")
    shutil.copytree(hidden, work / "hidden")
    shutil.copy(HERE / "common.zig", work / "common.zig")
    box = Box(sock) if sock else None
    there = "/dev/shm/dod-grade"
    if box:
        box.must(f"rm -rf {there}")
        box.send(work, there)
        box.must(f"chown -R 1001:100 {there}")

    def call(command: list[str], seconds: int) -> tuple[bool, str]:
        """Run in the grading directory, here or on the box."""
        try:
            if box:
                caches = (
                    f"ZIG_LOCAL_CACHE_DIR={there}/zl ZIG_GLOBAL_CACHE_DIR={there}/zg"
                )
                user = "setpriv --reuid=1001 --regid=100 --clear-groups --no-new-privs"
                line = f"cd {there} && {user} env {caches} {shlex.join(command)}"
                done = box.ssh(line, timeout=seconds)
            else:
                env = environment(args.zig, work)
                done = subprocess.run(
                    command,
                    cwd=work,
                    env=env,
                    capture_output=True,
                    timeout=seconds,
                    check=False,
                )
        except subprocess.TimeoutExpired:
            if box:
                box.ssh("pkill -9 -u 1001")
            return False, "timeout"
        return done.returncode == 0, done.stderr.decode(errors="replace")

    def driver(mode: str) -> str | None:
        command = [
            box.zig if box else str(args.zig),
            "build-exe",
            f"-O{mode}",
            f"-femit-bin={mode}",
        ]
        command += [
            x for dep in ("common", "lib", "plain", "dense") for x in ("--dep", dep)
        ]
        command += [
            "-Mroot=hidden/driver.zig",
            "-Mcommon=common.zig",
            "-Mlib=lib/root.zig",
        ]
        command += ["-Mplain=hidden/plain.zig", "-Mdense=hidden/dense.zig"]
        built, text = call(command, 600)
        return None if built else text[:2000]

    def execute(mode: str, *argv: str) -> tuple[bool, str]:
        return call([f"./{mode}", *argv], 300)

    record["correct"] = False
    if failure := driver("safe"):
        record["failure"] = f"build: {failure}"
        return record
    passed, text = execute("safe")
    if not passed:
        record["failure"] = f"check: {text[:2000]}"
        return record
    record["correct"] = True
    path = args.tasks / record["task"] / "measure"
    measure = path.read_text().strip() if path.exists() else "time"
    if measure == "simple":
        # The plain version is right here, so a new map is the mistake.
        before = (args.tasks / record["task"] / "start.zig").read_text()
        had = len(re.findall(MAPS, before))
        record["improved"] = sum(len(re.findall(MAPS, text)) for text in code) <= had
        return record
    if record["task"] == "listeners":
        return record
    if failure := driver("fast"):
        record["failure"] = f"fast build: {failure}"
        return record
    passed, text = execute("fast", "bench")
    if passed:
        record["bench"] = json.loads(text)
        record["load_grade"] = box.load() if box else os.getloadavg()[0]
        if gated(record["task"]):
            record["improved"] = improved(record["bench"], measure)
    else:
        record["failure"] = f"bench: {text[:2000]}"
    return record


def command_run(args: argparse.Namespace) -> None:
    if not args.remote:
        # Here the working directory and the skill paths name the eval.
        raise SystemExit(
            "run needs --remote: a local run shows the agent the eval's paths"
        )
    for spec in args.arm:
        arm, _, paths = spec.partition("=")
        target = SCRATCH / args.round / "skills" / arm
        shutil.rmtree(target, ignore_errors=True)
        target.mkdir(parents=True)
        for path in filter(None, paths.split(",")):
            shutil.copytree(path, target / Path(path).name)
        kept = RUNS / args.round / "skills" / arm
        shutil.rmtree(kept, ignore_errors=True)
        shutil.copytree(target, kept)
    arms = [spec.partition("=")[0] for spec in args.arm]
    # Trial by trial, so a round that is cut short is still balanced.
    order = product(range(args.reps), args.task, arms, args.model)
    cells = [(task, arm, model, rep) for rep, task, arm, model in order]
    each_box(args, cells, lambda cell, sock: run_cell(args, cell, sock))


def each_box[T](
    args: argparse.Namespace, items: list[T], work: Callable[[T, str], str]
) -> None:
    """Share the items out over the machines, one at a time on each.

    An item that fails is reported and left undone, so the next call retries it.
    """
    free: Queue[str] = Queue()
    for sock in args.remote or [""]:
        free.put(sock)

    def one(item: T) -> str:
        sock = free.get()
        try:
            return work(item, sock)
        except (RuntimeError, subprocess.SubprocessError, OSError) as error:
            return f"ERROR {item}: {str(error)[:200]}"
        finally:
            free.put(sock)

    with ThreadPoolExecutor(free.qsize()) as pool:
        for line in pool.map(one, items):
            print(line, flush=True)


def command_grade(args: argparse.Namespace) -> None:
    def grade(path: Path, sock: str) -> str:
        record = grade_cell(args, path.parent, sock)
        (path.parent / "grade.json").write_text(json.dumps(record, indent=1))
        return (
            f"{path.parent.relative_to(RUNS)} {'ok' if record['correct'] else 'FAIL'}"
        )

    done = sorted((RUNS / args.round).glob("*/*/*/*/run.json"))
    each_box(
        args,
        [p for p in done if args.again or not (p.parent / "grade.json").exists()],
        grade,
    )


def command_oracle(args: argparse.Namespace) -> None:
    """Grade the references as if agents wrote them.

    The good one must pass. Where the plain one is the mistake, it must be
    correct and still fail, or the task measures nothing.
    """
    for task in args.task:
        for which in ("dense", "plain"):
            out = RUNS / args.round / "oracle" / task / which
            shutil.rmtree(out, ignore_errors=True)
            (out / "src").mkdir(parents=True)
            shutil.copy(args.tasks / task / f"hidden/{which}.zig", out / "src/root.zig")
            (out / "session.jsonl").write_text("")
            (out / "run.json").write_text(json.dumps({"task": task}))
            record = grade_cell(args, out, (args.remote or [""])[0])
            (out / "grade.json").write_text(json.dumps(record, indent=1))
            want = which == "dense" or "improved" not in record or "bench" not in record
            good = record["correct"] and record.get("improved", True) == want
            shown = record.get("bench", record.get("failure", "correct"))
            print(task, which, "ok" if good else "FAIL", shown, flush=True)


def command_report(args: argparse.Namespace) -> None:
    cells: dict[tuple[str, str, str], list[dict]] = {}
    for path in sorted((RUNS / args.round).glob("*/*/*/*/grade.json")):
        r = json.loads(path.read_text())
        cells.setdefault((r["task"], slug(r["model"]), r["arm"]), []).append(r)
    print(
        "| Task | Model | Arm | Correct | Skill reads | Live/peak bytes per item | Time vs plain | Lines | Signals | Cost |"
    )
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for (task, model, arm), rs in sorted(cells.items()):
        timed = [r["bench"] for r in rs if "bench" in r]
        live = ", ".join(
            f"{b['lib']['live_per_item']:.0f}/{b['lib']['peak_per_item']:.0f}"
            for b in timed
        )
        speed = ", ".join(f"{b['lib']['ns'] / b['plain']['ns']:.2f}" for b in timed)
        if timed:
            refs = [
                (
                    b["plain"]["live_per_item"],
                    b["dense"]["live_per_item"],
                    b["dense"]["ns"] / b["plain"]["ns"],
                )
                for b in timed
            ]
            live += f" (plain {refs[0][0]:.0f}, dense {refs[0][1]:.0f})"
            speed += f" (dense {statistics.median(x[2] for x in refs):.2f})"
        correct = f"{sum(r['correct'] for r in rs)}/{len(rs)}"
        if gated(task):
            correct += (
                f", improved {sum(r.get('improved', False) for r in rs)}/{len(rs)}"
            )
        lines = ", ".join(str(r["code_lines"]) for r in rs)
        signals = "; ".join("+".join(r["signals"]) or "none" for r in rs)
        cost = sum(r["cost"] for r in rs)
        bodies = [x for r in rs for x in r["read"] if x.endswith("/SKILL.md")]
        loads = ", ".join(
            f"{n.split('/')[0]} {bodies.count(n)}" for n in sorted(set(bodies))
        )
        print(
            f"| {task} | {model} | {arm} | {correct} | {loads} | {live} | {speed} | {lines} | {signals} | ${cost:.2f} |"
        )
    flagged = [r for rs in cells.values() for r in rs if r["leaked"] or r["exit"] != 0]
    for r in flagged:
        print(
            f"check {r['task']}/{r['arm']}/{slug(r['model'])}/{r['rep']}: exit {r['exit']}, leaked {r['leaked']}"
        )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("run", "oracle", "grade", "report"))
    parser.add_argument("--round", required=True)
    parser.add_argument("--zig", type=Path, default=shutil.which("zig"))
    parser.add_argument(
        "--arm", action="append", default=[], help="NAME=SKILLDIR,SKILLDIR"
    )
    parser.add_argument("--model", action="append", default=[])
    parser.add_argument("--task", action="append", default=[])
    parser.add_argument(
        "--prompt",
        choices=("prompt", "brief"),
        default="prompt",
        help="brief leaves out how the data is used",
    )
    parser.add_argument("--reps", type=int, default=3)
    parser.add_argument(
        "--again", action="store_true", help="grade cells that have a grade"
    )
    parser.add_argument(
        "--remote",
        action="append",
        default=[],
        help="ssh ControlPath of a machine to run on; repeat it to use several, one cell at a time each",
    )
    parser.add_argument(
        "--tasks", type=Path, default=TASKS, help="another directory of tasks"
    )
    args = parser.parse_args()
    args.task = args.task or sorted(p.name for p in args.tasks.iterdir())
    if args.command != "report" and args.zig is None:
        parser.error("zig is not on PATH; pass --zig")
    {
        "run": command_run,
        "oracle": command_oracle,
        "grade": command_grade,
        "report": command_report,
    }[args.command](args)
    return 0


if __name__ == "__main__":
    sys.exit(main())

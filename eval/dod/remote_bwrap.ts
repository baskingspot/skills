/**
 * Air-gapped remote-sandbox extension for pi evals on EC2 fleet boxes.
 *
 * Keeps the LLM loop & API keys strictly local while executing read/write/edit/bash
 * on the remote fleet box inside an unprivileged, network-isolated bubblewrap sandbox.
 *
 * Usage:
 *   pi -e ./remote_bwrap.ts --no-extensions --no-mcp --no-context-files --no-skills \
 *      --tools read,write,edit,bash \
 *      --remote-sock /tmp/ec2bench-... \
 *      --remote-dir /dev/shm/trial-123 \
 *      [--remote-skill /dev/shm/skill-arm]
 */

import { spawn } from "node:child_process";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import {
  type BashOperations,
  createBashTool,
  createEditTool,
  createReadTool,
  createWriteTool,
  type EditOperations,
  type ReadOperations,
  type WriteOperations,
} from "@earendil-works/pi-coding-agent";

interface SandboxCfg {
  sock: string;
  trialDir: string;
  skillDir: string | null;
  localCwd: string;
}

function shQuote(s: string): string {
  return `'${s.replaceAll("'", "'\\''")}'`;
}

function buildRemoteWrapper(cfg: SandboxCfg, innerCmd: string): string {
  // Runs innerCmd as UID 1001 inside air-gapped bwrap on the remote EC2 box.
  const skillBind = cfg.skillDir ? `--ro-bind ${shQuote(cfg.skillDir)} /skill` : "";
  const bwrapArgs = [
    `exec setpriv --reuid=1001 --regid=100 --clear-groups --no-new-privs`,
    `"$NIX_PROF/bin/bwrap"`,
    `--unshare-net --unshare-pid --unshare-uts --unshare-ipc --die-with-parent`,
    `--ro-bind /nix/store /nix/store`,
    `--ro-bind /run/current-system /run/current-system`,
    `--ro-bind /opt/zig /opt/zig`,
    `--ro-bind /etc /etc`,
    `--symlink /run/current-system/sw/bin /bin`,
    `--symlink /run/current-system/sw/bin/env /usr/bin/env`,
    `--proc /proc --ro-bind /sys /sys --dev /dev`,
    `--bind ${shQuote(cfg.trialDir + "/tmp")} /tmp`,
    `--bind ${shQuote(cfg.trialDir + "/work")} /work`,
    `--bind ${shQuote(cfg.trialDir + "/zig-global")} /zig-global`,
    skillBind,
    `--chdir /work --clearenv`,
    `--setenv PATH "/opt/zig:$NIX_PROF/bin:/run/current-system/sw/bin"`,
    `--setenv HOME /tmp/home`,
    `--setenv ZIG_GLOBAL_CACHE_DIR /zig-global`,
    `--setenv ZIG_LOCAL_CACHE_DIR /work/.zig-cache`,
    `--setenv ZIG_LOCAL_PKG_DIR /zig-global/p`,
    `-- /bin/sh -c ${shQuote(innerCmd)}`,
  ]
    .filter(Boolean)
    .join(" ");
  return `set -e; NIX_PROF=$(readlink -f /root/.nix-profile); ${bwrapArgs}`;
}

function sshSandboxExec(cfg: SandboxCfg, innerCmd: string, stdinBuf?: Buffer): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const wrapped = buildRemoteWrapper(cfg, innerCmd);
    const child = spawn(
      "ssh",
      [
        "-o",
        `ControlPath=${cfg.sock}`,
        "-o",
        "ControlMaster=no",
        "-o",
        "BatchMode=yes",
        "root@dummy",
        wrapped,
      ],
      { stdio: [stdinBuf ? "pipe" : "ignore", "pipe", "pipe"] },
    );
    const chunks: Buffer[] = [];
    const errChunks: Buffer[] = [];
    child.stdout.on("data", (d) => chunks.push(d));
    child.stderr.on("data", (d) => errChunks.push(d));
    child.on("error", reject);
    child.on("close", (code) => {
      if (code !== 0) {
        reject(new Error(`remote(${code}): ${Buffer.concat(errChunks).toString()}`));
      } else {
        resolve(Buffer.concat(chunks));
      }
    });
    if (stdinBuf && child.stdin) {
      child.stdin.end(stdinBuf);
    }
  });
}

function mapPath(p: string, localCwd: string): string {
  if (p.startsWith("/work") || p.startsWith("/skill") || p.startsWith("/tmp")) return p;
  if (p === localCwd) return "/work";
  if (p.startsWith(localCwd + "/")) return "/work/" + p.slice(localCwd.length + 1);
  return p;
}

function makeReadOps(cfg: SandboxCfg): ReadOperations {
  return {
    readFile: (p) => sshSandboxExec(cfg, `cat -- ${shQuote(mapPath(p, cfg.localCwd))}`),
    access: (p) =>
      sshSandboxExec(cfg, `test -r ${shQuote(mapPath(p, cfg.localCwd))}`).then(() => {}),
    detectImageMimeType: async () => null,
  };
}

function makeWriteOps(cfg: SandboxCfg): WriteOperations {
  return {
    writeFile: async (p, content) => {
      const target = mapPath(p, cfg.localCwd);
      const buf = Buffer.isBuffer(content) ? content : Buffer.from(content, "utf-8");
      await sshSandboxExec(cfg, `cat > ${shQuote(target)}`, buf);
    },
    mkdir: (dir) =>
      sshSandboxExec(cfg, `mkdir -p -- ${shQuote(mapPath(dir, cfg.localCwd))}`).then(() => {}),
  };
}

function makeEditOps(cfg: SandboxCfg): EditOperations {
  const r = makeReadOps(cfg);
  const w = makeWriteOps(cfg);
  return { readFile: r.readFile, access: r.access, writeFile: w.writeFile };
}

function makeBashOps(cfg: SandboxCfg): BashOperations {
  return {
    exec: (command, cwd, { onData, signal, timeout }) =>
      new Promise((resolve, reject) => {
        const remoteCwd = mapPath(cwd, cfg.localCwd);
        const inner = `mkdir -p /tmp/home && cd ${shQuote(remoteCwd)} && ${command}`;
        const wrapped = buildRemoteWrapper(cfg, inner);
        const child = spawn(
          "ssh",
          [
            "-o",
            `ControlPath=${cfg.sock}`,
            "-o",
            "ControlMaster=no",
            "-o",
            "BatchMode=yes",
            "root@dummy",
            wrapped,
          ],
          { stdio: ["ignore", "pipe", "pipe"] },
        );
        let timedOut = false;
        const timer = timeout
          ? setTimeout(() => {
              timedOut = true;
              child.kill();
            }, timeout * 1000)
          : undefined;
        child.stdout.on("data", onData);
        child.stderr.on("data", onData);
        child.on("error", (e) => {
          if (timer) clearTimeout(timer);
          reject(e);
        });
        const onAbort = () => child.kill();
        signal?.addEventListener("abort", onAbort, { once: true });
        child.on("close", (code) => {
          if (timer) clearTimeout(timer);
          signal?.removeEventListener("abort", onAbort);
          if (signal?.aborted) reject(new Error("aborted"));
          else if (timedOut) reject(new Error(`timeout:${timeout}`));
          else resolve({ exitCode: code });
        });
      }),
  };
}

export default function (pi: ExtensionAPI) {
  pi.registerFlag("remote-sock", { description: "SSH ControlPath socket", type: "string" });
  pi.registerFlag("remote-dir", { description: "Remote trial directory", type: "string" });
  pi.registerFlag("remote-skill", {
    description: "Optional remote skill directory",
    type: "string",
  });

  const localCwd = process.cwd();
  const localRead = createReadTool(localCwd);
  const localWrite = createWriteTool(localCwd);
  const localEdit = createEditTool(localCwd);
  const localBash = createBashTool(localCwd);

  let cfg: SandboxCfg | null = null;

  const requireCfg = (): SandboxCfg => {
    if (!cfg) throw new Error("remote_bwrap: --remote-sock and --remote-dir are required");
    return cfg;
  };

  pi.registerTool({
    ...localRead,
    async execute(id, params, signal, onUpdate) {
      const tool = createReadTool(localCwd, { operations: makeReadOps(requireCfg()) });
      return tool.execute(id, params, signal, onUpdate);
    },
  });
  pi.registerTool({
    ...localWrite,
    async execute(id, params, signal, onUpdate) {
      const tool = createWriteTool(localCwd, { operations: makeWriteOps(requireCfg()) });
      return tool.execute(id, params, signal, onUpdate);
    },
  });
  pi.registerTool({
    ...localEdit,
    async execute(id, params, signal, onUpdate) {
      const tool = createEditTool(localCwd, { operations: makeEditOps(requireCfg()) });
      return tool.execute(id, params, signal, onUpdate);
    },
  });
  pi.registerTool({
    ...localBash,
    async execute(id, params, signal, onUpdate) {
      const tool = createBashTool(localCwd, { operations: makeBashOps(requireCfg()) });
      return tool.execute(id, params, signal, onUpdate);
    },
  });

  pi.on("session_start", async () => {
    const sock = pi.getFlag("remote-sock") as string | undefined;
    const trialDir = pi.getFlag("remote-dir") as string | undefined;
    const skillDir = (pi.getFlag("remote-skill") as string | undefined) || null;
    if (sock && trialDir) {
      cfg = { sock, trialDir, skillDir, localCwd };
    }
  });

  pi.on("before_agent_start", async (event) => {
    if (!cfg) return;
    return {
      systemPrompt: event.systemPrompt.replaceAll(localCwd, "/work"),
    };
  });
}

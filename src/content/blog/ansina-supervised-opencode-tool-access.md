---
pr: "https://github.com/giacchetta/ansina/pull/108"
slug: ansina-supervised-opencode-tool-access
title: "Ansina: OpenCode Under Process and Permission Control"
description: "Ansina replaced unmanaged OpenCode CLI calls with a supervised HTTP server, fail-closed permission checks, event accounting, and controlled tool access."
date: 2026-12-04
authors: [giacchetta]
tags: [ai-engineer, ai-agent]
---

Ansina now runs OpenCode through one supervised HTTP server—and refuses to inherit its hidden, unmanaged process tree.

The CLI runner is gone. Every non-`serve` OpenCode command could start a shared background service that Ansina did not own, cache stale configuration, and outlive the daemon. The replacement makes process ownership explicit, then checks the live server before accepting work.

⚙️ **Own the Process Lifecycle**

- **One server, one owner.** Ansina starts only `opencode --version` and its loopback `opencode serve`. Other commands could summon OpenCode’s shared service on port 49374, beyond the daemon’s control.

- **Readiness means ready.** Authenticated `GET /api/info` proves the API is answering; a TCP accept arrives about 80 ms earlier. Shutdown kills snapshotted descendants, and SQLite records let the next boot reap only a matching pid, start time, and argv.

- **Fail closed.** Each start checks live `GET /api/config`. `ask`, weaker, unreadable, or rule-less permissions stop the server, pause intake, and hold `/readyz` false. A dead leader can still leave reparented tool processes untraceable.

🔄 **Make HTTP Runs Observable**

- **Subscribe before prompting.** The runner listens to the global `GET /api/event` stream, waits for `server.connected`, filters by `data.sessionID`, and ends on the session’s succeeded, failed, or interrupted event.

- **Keep the evidence.** Captured event shapes feed one vocabulary for tool calls, results, errors, text, and permission denials. Unknown events are retained; real tool-call and denial counts are recorded with the terminal run status.

- **One gap remains.** The runner interrupts on timeout or cancellation, but does not answer permission requests. The permission event is unverified, and a real request has not been captured; that path is still unimplemented.

🛡️ **Bound Tool Access**

- **Pass through MCP without owning it.** Local and remote `[opencode.mcp]` servers receive only credentials named by their environment templates. Enabling one also allows `execute`—broader consent—while each tool is checked separately and operator denies win.

- **Provision the workspace deliberately.** Skills sync before server spawn; operator-owned `AGENTS.md` is copied byte-for-byte and its SHA-256 logged. Changes require an Ansina restart. Real OpenCode listed synced skills, but a model-driven skill invocation wasn’t tested.

- **Keep the denylist honest.** The opt-in bash profile puts mandatory deny globs after blanket allow rules. A real Mac Mini run made six tool calls and denied `sudo` and `ssh`; the globs are best-effort, not a sandbox. The default remains `allowlist`.

Real OpenCode and a real model. 2,443 unit tests, 100% coverage; 47 e2e tests.

Own the process. Enforce the boundary. 💥

#AIEngineering #SoftwareEngineering #OpenCode #MultiAgentSystems

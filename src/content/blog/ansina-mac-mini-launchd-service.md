---
pr: "https://github.com/giacchetta/ansina/pull/106"
slug: ansina-mac-mini-launchd-service
title: "Ansina: Mac Mini Launchd Service and Safe Deploys"
description: "Ansina now survives reboots, restarts its daemon on failure, and deploys with health checks and automatic rollback on the Mac Mini."
date: 2026-12-02
authors: [giacchetta]
tags: [ai-engineer, ai-agent]
---

Ansina now boots itself on the Mac Mini and rolls failed deployments back automatically.

M10 connects the service lifecycle to the production machine instead of stopping at local orchestration. Ansina has a launchd daemon, a real Mac Mini profile, an environment-delivery path, and a deploy driver that refuses dangerous work before touching SSH.

The result is a working service on M4 hardware, not just a packaged process. Reboots, process kills, health checks, telemetry, and OpenCode permissions now have operating evidence.

⚡ **Launchd Service Lifecycle**

- **Boot-surviving daemon** — `deploy/launchd/com.ansina.daemon.plist` installs as `root:wheel` mode `0600`, with `RunAtLoad`, `KeepAlive`, explicit log paths, and `uv run --extra mlx ansina --dev`.
- **Idempotent installation** — `scripts/install-service.sh` requires sudo, renders the template, runs `plutil -lint`, bootstraps with `launchctl`, and replaces changed plists through bootstrap and bootout.
- **Live recovery evidence** — A `SIGKILL` moved launchd runs from 1 to 2 and restored `/readyz`; a FileVault auth restart and plain reboot both made it ready by itself in roughly 41 seconds and 1 minute.

🔄 **Production Deployments**

- **Fast rejection** — `make remote-deploy` refuses a dirty worktree or unpushed HEAD before SSH. The driver streams `scripts/remote-deploy-run.sh` over stdin, so the remote checkout can be absent and the running script cannot overwrite itself.
- **Commit-level rollback** — The remote script records HEAD, fetches and detaches the target commit, syncs locked MLX dependencies, restarts the launchd job, and polls `/healthz` plus `/readyz`.
- **Deliberate failure proven** — A throwaway branch containing a syntax error in `__main__.py` failed health checks, rolled back to the previous commit, restored service health, and returned a non-zero exit.

⚙️ **Production Preflight**

- **Environment parity** — A gitignored mode-600 `.env` supplies service and CLI secrets without changing Ansina's own environment-loading code. The launchd shell mirrors `env -i`, `HOME`, `PATH`, and the `.env` file exactly.
- **Pinned components** — `make remote-preflight` runs real Vector and OpenCode preflight checks over SSH and reports external commands, exit codes, and a final PASS or FAIL for each component.
- **Permission enforcement closed** — OpenCode v2's `debug config` shape is now parsed as ordered documents and rules. Managed loosenings are refused, and a literal `ask` anywhere in the permission structure stops preflight.

🛡️ **The Honest Edge**

- **The hard limitation** — The effective-permission check skips itself when command output or shape cannot be parsed. This is fail-open only for the unknown, with a warning; normal and synthetic loosened configurations are fail-closed.
- **The remaining gap** — The production database template can start from a new empty database and print a bootstrap admin token once. Fresh hosts must copy the old database or preserve the configured database path.
- **The broad verification** — `make check` passed with strict Ruff, formatting, mypy, 2182 tests, and 100.00% coverage. Live `/readyz` reported database, heart, heart_tick, OpenCode, and startup all true.

The service, deploy, and permissions checks are now real host behavior. 🔧

#AIEngineering #SoftwareEngineering #AiAgents #MacMini #OpenCode #launchd

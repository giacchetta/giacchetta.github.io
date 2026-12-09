---
pr: "https://github.com/giacchetta/ansina/pull/110"
slug: ansina-daily-autonomy-loop
title: "Ansina: The Daily Autonomy Loop"
description: "Ansina adds persisted OpenCode sessions, gated daily starts, end-of-day handoffs, budget limits, and verified GitHub MCP passthrough."
date: 2026-12-09
authors: [giacchetta]
tags: [ai-engineer, ai-agent, ai-orcherstrator]
---

Ansina now starts one persisted OpenCode session each local day, gates it, and hands it off overnight.

The PR closes the gap between a persistent executor and a real daily operating loop. Ansina now keeps calendar-day state, opens a gated work window, compacts or closes sessions at the end of the day, and passes a real GitHub MCP server through OpenCode without adding GitHub-specific application code.

This is stitched autonomy, not a live claim: scripted runners proved the loop, while real-model compaction, forked continuations, and the live Heart tick remain follow-up work.

⚡ **Persistent Daily State**

- **One session per day** — `0015_opencode_sessions.sql` stores active, compacted, and closed sessions by unique local day. `OpencodeSessionRepository` and `DailySessionService` survive restarts.
- **Local midnight wins** — `RunEvent.session_id` reads `data.sessionID` from the HTTP runner. Injected-clock tests cover New York DST, Tokyo, and host zones; straddling midnight stays on the submission day.
- **Agenda is configurable** — `[opencode.agenda]` validates work days, strict wall-clock windows, exactly `{date}` and `{weekday}` prompt placeholders, prompt lengths, and three templates. It does nothing until a gated caller starts work.

⚙️ **Gated Autonomous Starts**

- **One gate decision** — `AgendaGates.facts()` orders disabled, outside-window, paused intake, active run, cooldown, run cap, and minutes cap. The Heart reads the same facts that `AgendaStartHandler` enforces.
- **The Heart decides when** — `AgendaStateSource` publishes the work window, executor state, today's usage, session, and last result. The handler submits only on `act`, adds `origin=agenda`, and uses kickoff or continuation appropriately.
- **Honest budget edges** — Six runs, 240 minutes, and a 15-minute cooldown are defaults. Manual runs count toward usage but cannot be blocked. Running elapsed time affects the next start; crash-swept runs may overstate downtime safely.

🧪 **Bench, Handoff, Passthrough**

- **Prompting was measured** — Seventeen agenda fixtures reached 100% on a Mac Mini M4 with `gemma-4-e2b-it-4bit` after strict prompt wording missed 41.2%. The corrected prompt keyed starts to the state verdict itself.
- **End of day needs reality** — `DayCloser` polls every 30 seconds, hands off, compacts, and closes failures. Scripted runs proved the flow; empty-session compaction and fork probes failed, so real continuation moved to follow-up work.
- **GitHub MCP passed** — A real smoke run connected GitHub MCP, counted two tool calls, allowed the scoped repo, denied a private repo outside the grant, and emitted valid telemetry. A serialized-URL redaction bug found by the run now redacts values before `json.dumps`.

The loop is real in code and persisted state. The next proof is real-model continuity across days. 💥

#AIEngineering #SoftwareEngineering #AIAgents #OpenCode

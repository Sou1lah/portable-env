---
name: Session management
description: How to name, file, hand off and resume OpenCode sessions on this machine
---

# Session management

## Naming

- Short and specific, 3-6 words: `Install Figma MCP`, `Huawei ICT auto-join`.
- Never leave `New session - <date>` or one-word titles (`Comp`, `hey`) in place.
- The title describes the work, not the mood.

## Sections (filing)

Sessions are grouped by the directory they run in. The sections and the full rulebook live in `~/Projects/automation/session-organizer/README.md`; the `Weekly session tidy-up` automation applies it every Tuesday at 18:00.

Main sections: `~/Projects/<name>`, `~/Learning`, `~/Documents`; the portable session keeps runtime state under `$PORTABLE_RUNTIME/private` and syncs with `sync` before exit.

Use the OpenCode tools (`session.rename`, `session.move`) - never edit the session database by hand.

## Hygiene

- One task per session; start fresh when the topic changes.
- Long session? Run `/handoff` before ending.
- A session is not project memory: durable knowledge goes to `docs/` or the Obsidian vault.
- Subagent sessions are children of their parent; never rename or move them.

## Resume

`/resume` reads the project handoff and current state, then continues. Without a handoff, reconstruct context from git log and docs.

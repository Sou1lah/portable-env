---
name: Project management
description: Lifecycle for projects on this machine - init, plan, execute, handoff, maintain
---

# Project management

## Lifecycle

1. **Init** - repo + git + `AGENTS.md` + `docs/` skeleton + `.index/` in `.gitignore`.
2. **Discovery** - explore, then write `overview.md` and `project-map.md`.
3. **Plan** - `roadmap.md` (milestones) and `tasks.md` (small, actionable).
4. **Execute** - one task at a time, tests with the change, a decision record when a choice is made.
5. **Handoff** - `session-handoff.md` + `current-state.md` before ending.
6. **Maintain** - refresh the index after big changes; prune stale docs.
7. **Done** - final architecture note; move reusable lessons to the global notes.

## Rules

- Tasks must be verifiable ("add X and test Y", not "improve X").
- Many small commits beat one giant one.
- Every accepted decision gets a record; never reverse one silently.
- No secrets in docs - reference the `secrets/` path instead.

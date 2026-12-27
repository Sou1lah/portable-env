---
description: Start a session with full project context
---

Load context before doing anything:

1. Read `AGENTS.md` in the project root, if present.
2. Read `docs/state/current-state.md` and `docs/state/session-handoff.md`, if present.
3. Read `docs/architecture/project-map.md`, if present.
4. Run `git status --short` and `git log --oneline -10` (skip if not a git repo).
5. Read `docs/planning/tasks.md` for open tasks.

Then reply with a short brief:

- what this project is,
- where it stands right now,
- where the last session stopped,
- the 3 most likely next actions.

Do not change any files in this step.

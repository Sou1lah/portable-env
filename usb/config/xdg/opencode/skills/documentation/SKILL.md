---
name: Documentation
description: Write and maintain project docs that stay true to the code
---

# Documentation

## Layout

```
docs/
├── overview.md                  what it is, who it serves
├── architecture/project-map.md  where things live
├── decisions/NNN-slug.md        why a choice was made
├── features/<name>.md           how a feature works
├── planning/roadmap.md          milestones
├── planning/tasks.md            actionable work
└── state/
    ├── current-state.md         snapshot now
    └── session-handoff.md       where the last session stopped
```

## Rules

- One fact, one place. Link instead of copying.
- Decision records: context, decision, alternatives, consequences, date.
- `current-state.md` is a snapshot; handoffs are per session and get replaced, not appended forever.
- Verify claims against the code before writing them; mark uncertainty explicitly.
- Update docs in the same change that alters architecture, routes or models.
- No transcript dumps - summarize.

## Style

Short headings, tables for inventories, paths in backticks, no marketing tone.

---
name: Codebase exploration
description: How to understand an unfamiliar repository before changing it
---

# Codebase exploration

## Order

1. `AGENTS.md`, `README.md` and `docs/` first - the map may already exist.
2. `docs/architecture/project-map.md` if present; otherwise build it with `/index`.
3. Manifests and entry points (`package.json`, `pyproject.toml`, `main.*`, `src/`).
4. Grep for the feature vocabulary before opening random files.
5. Use LSP (definitions/references) once you know the names.

## Rules

- Read before editing; never infer a file's role from its name alone.
- Prefer 3-5 targeted greps over reading the whole tree.
- Keep a scratch list of the files that matter; drop it when done.
- Do not build a semantic index for a one-off question - `.index/` is for repeated, large-scale work.
- If the docs contradict the code, trust the code and flag the doc as stale.

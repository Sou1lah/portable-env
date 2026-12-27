---
description: Build or refresh the project map (Level 1 index)
---

Refresh `docs/architecture/project-map.md` for this project.

1. Inventory the repo: directory tree (ignore `node_modules`, `.venv`, `dist`, `build`, `.git`, `.index`), entry points, manifests (`package.json`, `pyproject.toml`, `Cargo.toml`, `go.mod`, ...).
2. Identify the main modules and what each owns, API routes, database models/migrations, external services.
3. Write or update `docs/architecture/project-map.md` with: purpose, stack, entry points, a module table (path -> responsibility), data model, request/data flow, and "where to change X" hints.
4. Verify every claim against the code; mark uncertain sections as TODO instead of guessing.

Optional Level 2: if the project is large and an LSP/tree-sitter tool is available, write symbol metadata to `.index/symbols/`. Never commit `.index/`.

---
description: Review the current changes for correctness and missing tests
---

Review $ARGUMENTS (default: uncommitted changes plus the last commit).

1. Read `git diff` and `git diff --cached`; open the touched files fully, not just the hunks.
2. Check correctness, edge cases, security, and consistency with existing patterns.
3. Check tests: are the changes covered, and do existing tests still make sense?
4. Report findings by severity (blocker / should-fix / nit) with `file:line`, why it matters, and a suggested fix.

Do not edit files unless I ask you to fix a specific finding.

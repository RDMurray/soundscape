<!-- Copyright (c) Soundscape Community Contributers. -->

# Plan Documentation Standards

Use `docs/plans/` for active, implementation-tracked plans.

Active plans are current-state steering docs, not full historical logs.

## Required Structure
Each active plan document should include:
- Summary: goal and why it matters.
- Scope: what is in and out.
- Current status: concise state as of an explicit date.
- Progress updates: recent completed work that explains the current frontier.
- Next steps: ordered, concrete actions.

## Update Rules
- After implementation in a plan's scope, update that plan in the same change.
- Keep `Current status`, `Progress updates`, and `Next steps` accurate.
- Mark completed items clearly and add the next actionable items.
- Keep entries concise and decision-oriented.
- Rewrite plans when the trajectory changes; do not stack contradictory historical notes.
- When one plan becomes the single source of truth for an initiative, retire duplicate “north star” guidance instead of keeping two active architectural targets.
- Keep only the recent, high-signal progress needed to understand the current frontier. Put deep history in plan artifacts or rely on git history.

## Naming
- Prefer `<topic>_plan.md` (example: `modularization_plan.md`).
- Keep one active plan per major initiative when possible.

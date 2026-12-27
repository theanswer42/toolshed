# 40: Secret scan: refuse commits and pushes when the local scan isn't set up

## Context
Nothing made sure a clone had its git hooks. The owner's machine and the sandbox both committed unscanned.

## Decisions
- Hooks are set up per repo with `make setup`, and `make lint` fails without them. The first plan was one hooks directory for the machine through `core.hooksPath`. The owner rejected it: it is another tool to maintain, and it would run other repos' pre-commit configs.
- A push hook closes the gap before the first `make lint`. It catches commits made before setup or with `--no-verify`.
- The push scan covers every local branch and tag. pre-commit passes only the first ref of a push to its hooks (tested with 4.7.0), so scanning just that ref would miss the others. The cost: a secret on one local branch blocks pushing any branch.
- Merges are scanned with `--diff-merges=first-parent`. By default betterleaks 1.10.1 misses a secret added while resolving a merge (tested).
- `make setup` checks for the tools but doesn't install them. `sandbox/README.md` has pinned, checksummed install steps that don't need uv.
- The sandbox entry point runs `pre-commit install` after the clone (INV-20), because an agent could forget.
- `verify --online` commits and pushes with `--no-verify`, so its checks still prove that GitHub does the rejecting.

## Open questions
- The CI scan of a PR's commits also misses secrets added in merges. That belongs to #41.

## Promoted
- The rules are in `standards/core.md`. The decision is in `sandbox/README.md`, and the invariant is in `sandbox/PROJECT_SPEC.md`.

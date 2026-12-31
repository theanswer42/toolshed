# 40: Secret scan: refuse commits and pushes when the local scan isn't set up

## Context
Nothing made sure a clone had its git hooks. The owner's machine and the sandbox both committed unscanned.

## Decisions
- Hooks are set up per repo with `make setup`, and `make lint` fails without them. The first plan was one hooks directory for the machine through a global `core.hooksPath`. The owner rejected it: it is another tool to maintain, and it would run other repos' code.
- The second plan used pre-commit. The owner asked what it gave us. It pinned the linters, which package managers do anyway, and it tells push hooks about only the first ref of a push (tested with 4.7.0). Plain scripts in `githooks/` replaced it.
- Hooks only scan for secrets. Linting is in `make lint` and CI.
- Tools go in a git-ignored `.bin/` in the repo (the owner's proposal), because repos on one machine can need different versions. Each worktree has its own.
- The push hook scans only the commits being pushed, so a secret on another local branch doesn't block it. It catches commits made before setup or with `--no-verify`.
- Merges are scanned with `--diff-merges=first-parent`. By default betterleaks 1.10.1 misses a secret added while resolving a merge (tested).
- The sandbox entry point sets `core.hooksPath` after the clone (INV-20), because an agent could forget. Until the agent runs `make setup`, the hooks use the image's betterleaks.
- `verify --online` commits and pushes with `--no-verify`, so its checks still prove that GitHub does the rejecting.

## Open questions
- The CI scan of a PR's commits also misses secrets added in merges. That belongs to #41.

## Promoted
- The rules are in `standards/core.md`. The decision is in `sandbox/README.md`, and the invariant is in `sandbox/PROJECT_SPEC.md`.

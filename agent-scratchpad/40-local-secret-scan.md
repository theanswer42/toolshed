# 40: Secret scan: refuse commits and pushes when the local scan isn't set up

## Context
Nothing made sure a clone had its git hooks. The owner's machine and the sandbox both committed unscanned.

## Decisions
- Hooks are set up per repo with `make setup`, and `make lint` fails without them. The first plan was one hooks directory for the machine through a global `core.hooksPath`. The owner rejected it: it is another tool to maintain, and it would run other repos' code.
- The second plan used pre-commit. The owner asked what it gave us. It pinned the linters, which package managers do anyway, and it tells push hooks about only the first ref of a push (tested with 4.7.0). Plain scripts in `githooks/` replaced it.
- Hooks only scan for secrets. Linting is in `make lint` and CI.
- Tools go in a git-ignored `.bin/` in the repo (the owner's proposal), because repos on one machine can need different versions. Each worktree has its own.
- shellcheck and shfmt come from apt (the owner's decision), because we trust Debian and Ubuntu as a source. The cost is that versions differ: 0.9.0 in CI, 0.10.0 on Debian 13. Both report SC2317 falsely for functions called indirectly, so the scripts that do that disable it. Downloaded binaries such as betterleaks are the exception.
- The push hook scans only the commits being pushed, so a secret on another local branch doesn't block it. It catches commits made before setup or with `--no-verify`.
- Merges are scanned with `--diff-merges=first-parent`. By default betterleaks 1.10.1 misses a secret added while resolving a merge (tested).
- The sandbox entry point sets `core.hooksPath` after the clone (INV-20), because an agent could forget. Until the agent runs `make setup`, the hooks use the image's betterleaks.
- `verify --online` commits and pushes with `--no-verify`, so its checks still prove that GitHub does the rejecting.

## Open questions
- Should gitleaks replace betterleaks? Debian 13 and Ubuntu 24.04 package gitleaks 8.16.0, which betterleaks grew out of. It found a fake GitHub token with its default rules. It would need its own config, and the rest of the rules weren't compared.
- The CI scan of a PR's commits also misses secrets added in merges. That belongs to #41.

## Promoted
- The rules are in `standards/core.md`. The decision is in `sandbox/README.md`, and the invariant is in `sandbox/PROJECT_SPEC.md`.

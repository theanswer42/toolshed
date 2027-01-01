# sandbox

Read `PROJECT_SPEC.md` and the standards its Applies section lists (`../standards/core.md` and `../standards/stacks/shell.md`) before changing anything. `README.md` explains how the pieces fit.

## Commands

- Build images: `docker compose -f sandbox/compose.yaml --profile task build`
- Offline checks: `sandbox/verify`
- Checks with real tokens: `sandbox/verify --online <owner/repo>` (needs the user's config and secrets)
- Show each check fails without its protection: `sandbox/tests/mutate [--online <owner/repo>]`
- Before the first commit in a clone: `make setup`, which installs the pinned tools into `.bin/`, turns on the git hooks, and lists any missing apt packages
- Lint: `make lint` (shellcheck, shfmt). It fails until `make setup` has run
- Test the secret-scan hooks: `make test`
- After changing `task --help`: `sandbox/docs/generate-cli`
- Pins with newer releases: `sandbox/check-updates` (exit 1 means updates are available)

## Notes

- Docker on the user's machine is rootless. Bind-mounted host files show up as root-owned inside containers.
- Never read, print, or copy anything in `~/.config/sandbox/secrets`. `task` and `verify` read it; you don't need to.
- Tasks are tracked as GitHub issues. Scratchpad files go in `agent-scratchpad/<issue>-<slug>.md`.
- Every change ends with the change report from principle 13, as the PR description.

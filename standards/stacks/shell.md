# Stack: shell

Defaults for projects, or parts of projects, written as shell scripts. They apply in addition to `core.md`. They are taken from the sandbox (`sandbox/`), the first project built this way.

Shell suits code where nearly every step calls another program, such as `docker`, `git`, or `gh`. Once a script grows logic worth testing with properties, move that logic to a language with a stack document.

## Default stack

| Concern | Default | Notes |
| --- | --- | --- |
| Shell | bash | Scripts start with `#!/usr/bin/env bash` and `set -euo pipefail` |
| Lint | shellcheck | Pinned, in `.bin/` |
| Format | shfmt | Pinned, in `.bin/`. Check mode (`--diff`) so it never rewrites files |
| Properties | A `verify` script | Runs assertions against the real system, one or more per invariant. It is one of `core.md`'s checks against the real system, not part of an offline test suite, so a check may reach the network when it has to. Checks that need credentials or the internet run behind a flag such as `--online`, so the default run works offline and in CI |
| Mutation testing | A `tests/mutate` script | Removes one protection at a time in a copy, and passes only if `verify` fails the expected invariant |

## Conventions

- Each script's header comment says what it does and names the T1 invariants it touches.
- Secrets never appear in command-line arguments or output, and stay out of environment variables wherever the program using them allows it. Pass them through files with restrictive modes, such as curl's `-K` config files.
- Parse JSON with `jq`, using filter files that `verify` tests against fixtures, offline.
- Exit codes are documented. Interface docs for a command are generated from its `--help` output.

## Setup and lint

Shell has no package manager, so shellcheck and shfmt are pinned in `scripts/tools.txt` and `make setup` downloads them into `.bin/`. `make lint` runs [`scripts/lint`](../../scripts/lint), which checks every shell script in the repo.

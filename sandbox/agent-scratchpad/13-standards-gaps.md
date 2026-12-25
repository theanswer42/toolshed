# #13 Sandbox spec: gaps against standards/ after the split

## Context

After #12 the sandbox applies `core` and `stacks/shell`. Four gaps listed in the issue; the two "depends on the standards" items were settled by 3ec935a on #12 (issue comment).

## Decisions

- `api()` in `task`: `--connect-timeout 10 --max-time 30`. curl has no separate read timeout; `--max-time` bounds the whole request, which is stricter. GitHub API responses here are small. No retries: the token-minting POST is not idempotent, and `task` fails loudly instead.
- Token revoke: added `--connect-timeout 5` next to the existing `--max-time 10`. `check-updates`: added `--connect-timeout 10` next to `--max-time 20`, and `timeout 30` on `git ls-remote` in `latest_tag()` (owner's call on the PR: it also covers the connect).
- "Agent spec" → "the standards its Applies section lists". "`open`" tier → the proxy's access described directly. Both are spec changes, logged in the change log.
- The pinned-base-images decision now stands on the pin's own reason. Dependabot is not in `stacks/shell.md`; that is an addition, not a deviation from a default, so the comment points at the README decision instead of a standard.

## Not done

- The Dockerfile's build-time `fetch()` (`curl --retry 3`) has no timeouts. It runs at image build, not in `task`; left out of scope.

## Promoted

- Nothing beyond the spec, README, and comment edits in the PR.

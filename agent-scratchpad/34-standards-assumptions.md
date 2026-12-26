# 34: Standards: monorepos, stateless services, and the betterleaks hook example

## Context
`standards/` assumed one project per repo, a `/data` volume in every service, and a betterleaks hook that builds from Go source.

## Decisions
- A project is a relatively stand-alone part of a repo with its own spec. Each app is a project and can hold several programs. Alternatives: one spec for all programs that share entities, or one per program. The owner's definition: each app holds its own business logic.
- An optional `PRODUCT_SPEC.md` holds what spans projects, and ranks above project specs.
- Code shared between projects is its own project. Code shared inside one project stays there.
- A shared library's interface docs are doc comments on what it exports. Alternative: a generated `docs/api.md`, which needs a generator and a check. A project can add one later.
- Network tiers are unchanged. A review suggested one tier per container instead of one per app. The owner declined: network rules for deployed apps will be worked out over time, and the sandbox's own network rules stay separate, in its project spec.
- The hook example passes `--config`. Tested with betterleaks v1.10.1: without it, the hook ignored a custom rule in the repo's `.betterleaks.toml`.

## Open questions
None.

## Promoted
- The rules are in `standards/core.md`, `standards/project-types/service.md`, and `standards/stacks/typescript.md`.

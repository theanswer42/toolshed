# #28 Let PR outcomes carry decisions for the owner

## Context

On #27 the reviewer posted a review plus a separate comment asking the owner for three decisions. The spec had no outcome for that. The design was settled with the owner in conversation; it differs from the issue's proposal in the first two decisions below.

## Decisions

- An implementer picks an option and builds it, then asks for confirmation. The issue had it hold the choice open for the owner.
- A spec change the issue doesn't call for stops the task, and the work is abandoned. Rejected: proposing it inside the PR.
- The rules for when to ask and how to disagree are in `standards/core.md`, because they apply outside the sandbox. The heading and where it goes are in `sandbox/claude/CLAUDE.md`.
- No new label or exit code: open decisions reuse `agent:needs-input` and 2.

## Open questions

- A design problem found while addressing a review: the PR stays open for the owner to close or keep. This wasn't discussed with the owner; it is raised on the PR.
- How the agent reports open decisions to the runner. Left to stage 2.

## Promoted

- `sandbox/PROJECT_SPEC.md`, `standards/core.md`, `sandbox/claude/CLAUDE.md`, and a README decision.

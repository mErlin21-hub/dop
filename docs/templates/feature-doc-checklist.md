# Feature Documentation Checklist

Use this checklist in each feature PR and commit review.

## Feature Summary

- What changed:
- Why it changed:
- User-visible behavior changes:

## Documentation Impact

- [ ] docs/features.md updated
- [ ] docs/architecture.md updated (if structure changed)
- [ ] docs/operations.md updated (if workflow/commands changed)
- [ ] docs/agent-context.md updated (if entry points/invariants changed)

## Testability Impact

- [ ] Tests added/updated under Tests/
- [ ] Edge cases and regressions covered
- [ ] Manual verification notes recorded

## Debugability Impact

- [ ] Debug events updated for key flow transitions
- [ ] Debug bridge command behavior documented (if changed)
- [ ] Failure signals documented

## Commit Footer Requirement

Each commit message must include:

- Docs-Update: yes|no
- Docs-Path: <doc path(s)> when Docs-Update is yes

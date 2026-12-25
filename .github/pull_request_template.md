## Summary

<!-- Briefly describe what changed and why. -->

## Verification Checklist

- [ ] `make test` passes (0 warnings across all targets)
- [ ] Added or updated unit tests in `Tests/DOpusTests/`
- [ ] Updated relevant documentation (`README.md` or `docs/**/*.md`)
- [ ] Commit message includes `Docs-Update: yes|no` (and `Docs-Path:` when `yes`)
- [ ] For macOS UI/IPC/transfer changes: ran `make e2e` (strict isolation passed)
- [ ] For major GUI changes: ran `make ui-test`
- [ ] For localization changes: validated `Resources/Localizable.xcstrings` via `xcrun xcstringstool compile`

## Notes for Reviewers

<!-- Screenshots, edge cases tested, or follow-ups. -->

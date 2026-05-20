#!/usr/bin/env bash
set -euo pipefail

if [[ "${GITHUB_EVENT_NAME:-}" != "pull_request" ]]; then
  echo "testability-gate: non-PR event, skipping source-vs-test delta check"
  exit 0
fi

BASE_SHA="${GITHUB_BASE_REF:-}"
HEAD_SHA="${GITHUB_SHA:-}"

if [[ -z "$BASE_SHA" || -z "$HEAD_SHA" ]]; then
  echo "testability-gate: missing base/head refs"
  exit 1
fi

# Ensure the base branch ref is available locally.
git fetch --no-tags --prune --depth=200 origin "$BASE_SHA":"refs/remotes/origin/$BASE_SHA" || true

RANGE="origin/$BASE_SHA...$HEAD_SHA"

SOURCE_CHANGED=$(git diff --name-only "$RANGE" -- "Sources/**/*.swift" | wc -l | tr -d ' ')
TESTS_CHANGED=$(git diff --name-only "$RANGE" -- "Tests/**/*.swift" | wc -l | tr -d ' ')

if [[ "$SOURCE_CHANGED" -eq 0 ]]; then
  echo "testability-gate: no source changes detected"
  exit 0
fi

if [[ "$TESTS_CHANGED" -eq 0 ]]; then
  echo "testability-gate: source code changed, but no test files changed"
  echo "Add or update tests in Tests/ for each feature change."
  exit 1
fi

echo "testability-gate: source changes ($SOURCE_CHANGED) and test changes ($TESTS_CHANGED) detected"

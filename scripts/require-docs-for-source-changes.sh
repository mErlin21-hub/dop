#!/usr/bin/env bash
set -euo pipefail

is_pr_context() {
  [[ "${GITHUB_EVENT_NAME:-}" == "pull_request" ]]
}

collect_changed_files() {
  if is_pr_context; then
    local base_ref="${GITHUB_BASE_REF:-}"
    local head_sha="${GITHUB_SHA:-}"

    if [[ -z "$base_ref" || -z "$head_sha" ]]; then
      echo "docs-gate: missing PR base/head refs" >&2
      return 1
    fi

    git fetch --no-tags --prune --depth=200 origin "$base_ref":"refs/remotes/origin/$base_ref" >/dev/null 2>&1 || true
    git diff --name-only "origin/$base_ref...$head_sha"
  else
    git diff --cached --name-only --diff-filter=ACMR
  fi
}

CHANGED_FILES="$(collect_changed_files)"

SOURCE_CHANGED=$(printf "%s\n" "$CHANGED_FILES" | grep -E '^Sources/.+\.swift$' || true)
SOURCE_CHANGED=$(printf "%s\n" "$SOURCE_CHANGED" | wc -l | tr -d ' ')

DOCS_CHANGED=$(printf "%s\n" "$CHANGED_FILES" | grep -E '^(docs/.+\.md|README\.md)$' || true)
DOCS_CHANGED=$(printf "%s\n" "$DOCS_CHANGED" | wc -l | tr -d ' ')

if [[ "$SOURCE_CHANGED" -eq 0 ]]; then
  echo "docs-gate: no source changes detected"
  exit 0
fi

if [[ "$DOCS_CHANGED" -eq 0 ]]; then
  echo "docs-gate: source code changed, but no docs files changed"
  echo "Update docs in docs/ or README.md in the same commit/PR."
  exit 1
fi

echo "docs-gate: source changes ($SOURCE_CHANGED) and docs changes ($DOCS_CHANGED) detected"

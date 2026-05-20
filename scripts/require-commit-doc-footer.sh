#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <commit-message-file>" >&2
  exit 1
fi

MSG_FILE="$1"
if [[ ! -f "$MSG_FILE" ]]; then
  echo "commit-footer-gate: commit message file not found: $MSG_FILE" >&2
  exit 1
fi

# Ignore comment lines from templates and blank lines.
MESSAGE_CONTENT=$(grep -Ev '^[[:space:]]*#' "$MSG_FILE" | sed '/^[[:space:]]*$/d' || true)

if [[ -z "$MESSAGE_CONTENT" ]]; then
  echo "commit-footer-gate: empty commit message" >&2
  exit 1
fi

FIRST_LINE=$(printf "%s\n" "$MESSAGE_CONTENT" | head -n 1)
if [[ "$FIRST_LINE" =~ ^Merge\  || "$FIRST_LINE" =~ ^Revert\  ]]; then
  echo "commit-footer-gate: merge/revert commit detected, skipping footer check"
  exit 0
fi

FOOTER_LINE=$(printf "%s\n" "$MESSAGE_CONTENT" | grep -E '^Docs-Update:[[:space:]]*(yes|no)$' | tail -n 1 || true)
if [[ -z "$FOOTER_LINE" ]]; then
  echo "commit-footer-gate: missing required footer: Docs-Update: yes|no"
  echo "Add one line at the end of your commit message, for example:"
  echo "  Docs-Update: yes"
  exit 1
fi

DOCS_UPDATED=$(printf "%s" "$FOOTER_LINE" | sed -E 's/^Docs-Update:[[:space:]]*(yes|no)$/\1/')

if [[ "$DOCS_UPDATED" == "yes" ]]; then
  if ! printf "%s\n" "$MESSAGE_CONTENT" | grep -Eq '^Docs-Path:[[:space:]]*.+$'; then
    echo "commit-footer-gate: Docs-Update is yes, but Docs-Path footer is missing"
    echo "Add at least one footer, for example:"
    echo "  Docs-Path: docs/features.md"
    exit 1
  fi
fi

echo "commit-footer-gate: footer check passed"

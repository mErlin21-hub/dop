#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

mkdir -p .githooks
chmod +x .githooks/pre-commit
chmod +x scripts/require-docs-for-source-changes.sh

git config core.hooksPath .githooks

echo "Git hooks installed. core.hooksPath=.githooks"

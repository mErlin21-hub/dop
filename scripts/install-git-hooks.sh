#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

mkdir -p .githooks
chmod +x .githooks/pre-commit
chmod +x .githooks/commit-msg
chmod +x scripts/require-tests-for-source-changes.sh
chmod +x scripts/require-docs-for-source-changes.sh
chmod +x scripts/require-commit-doc-footer.sh

git config core.hooksPath .githooks
git config commit.template .gitmessage

echo "Git hooks installed. core.hooksPath=.githooks"
echo "Commit template installed. commit.template=.gitmessage"

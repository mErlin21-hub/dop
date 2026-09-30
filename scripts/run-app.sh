#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

debug_flag="0"
if [[ "${1:-}" == "--debug" ]]; then
  debug_flag="1"
fi

# iCloud Drive re-adds FinderInfo to build products inside the repo, which breaks codesign.
scratch_path="${DOPUS_BUILD_DIR:-$HOME/Library/Caches/DOpus/build}"
binary_path="$(swift build --scratch-path "$scratch_path" --show-bin-path)/DOpus"

pkill -f "$binary_path" >/dev/null 2>&1 || true

swift build --scratch-path "$scratch_path" >/dev/null

if [[ ! -x "$binary_path" ]]; then
  echo "run-app: binary not found at $binary_path"
  exit 1
fi

DOPUS_DEBUG="$debug_flag" nohup "$binary_path" > /tmp/dopus-app.log 2>&1 &
app_pid=$!

echo "run-app: started pid=$app_pid debug=$debug_flag"

if [[ "$debug_flag" == "1" ]]; then
  for _ in {1..20}; do
    if printf '{"command":"dumpState"}\n' | nc 127.0.0.1 8787 >/dev/null 2>&1; then
      echo "run-app: debug bridge ready on 8787"
      exit 0
    fi
    sleep 0.2
  done
  echo "run-app: debug bridge did not become ready"
  exit 1
fi

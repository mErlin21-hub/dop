#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

if ! printf '{"command":"dumpState"}\n' | nc 127.0.0.1 8787 >/tmp/dopus-smoke-state.json 2>/dev/null; then
  echo "smoke-debug-bridge: bridge not reachable on 8787"
  exit 1
fi

if ! grep -q '"ok":true' /tmp/dopus-smoke-state.json; then
  echo "smoke-debug-bridge: dumpState failed"
  cat /tmp/dopus-smoke-state.json
  exit 1
fi

if ! printf '{"command":"tailLog","max":20}\n' | nc 127.0.0.1 8787 >/tmp/dopus-smoke-log.json 2>/dev/null; then
  echo "smoke-debug-bridge: tailLog failed"
  exit 1
fi

if ! grep -q '"ok":true' /tmp/dopus-smoke-log.json; then
  echo "smoke-debug-bridge: tailLog not ok"
  cat /tmp/dopus-smoke-log.json
  exit 1
fi

echo "smoke-debug-bridge: passed"

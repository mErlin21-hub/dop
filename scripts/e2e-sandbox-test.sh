#!/usr/bin/env bash
# Automated end-to-end test suite against the REAL compiled DOpus.app bundle.
# Runs entirely on invented files in a disposable /tmp sandbox and verifies that
# real UserDefaults, iCloud dopus-settings.json, and real dopus.sock are untouched.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="/Applications/DOpus.app"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [--app /path/to/DOpus.app]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

CLI="$APP/Contents/Helpers/dopus"
BIN="$APP/Contents/MacOS/DOpus"
REAL_ICLOUD_FILE="$HOME/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json"
REAL_SOCKET="$HOME/Library/Caches/DOpus/dopus.sock"

PASS_COUNT=0
FAIL_COUNT=0
APP_PID=""
SANDBOX_DIR=""

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '  [PASS] %s\n' "$1"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf '  [FAIL] %s\n' "$1" >&2
}

stop_app() {
  if [[ -n "$APP_PID" ]] && kill -0 "$APP_PID" 2>/dev/null; then
    kill "$APP_PID" 2>/dev/null || true
    for _ in $(seq 1 20); do
      kill -0 "$APP_PID" 2>/dev/null || break
      sleep 0.1
    done
    if kill -0 "$APP_PID" 2>/dev/null; then
      kill -9 "$APP_PID" 2>/dev/null || true
    fi
    wait "$APP_PID" 2>/dev/null || true
  fi
  APP_PID=""
}

cleanup() {
  stop_app
  if [[ -n "$SANDBOX_DIR" && -d "$SANDBOX_DIR" ]]; then
    rm -rf "$SANDBOX_DIR"
  fi
}
trap cleanup EXIT

defaults_hash() {
  if defaults export com.rvandlik.dopus - >/dev/null 2>&1; then
    defaults export com.rvandlik.dopus - | shasum -a 256 | awk '{print $1}'
  else
    echo "MISSING"
  fi
}

file_mtime() {
  if [[ -e "$1" ]]; then
    stat -f '%m' "$1"
  else
    echo "MISSING"
  fi
}

wait_for_socket() {
  local sock="$1"
  local i
  for i in $(seq 1 80); do
    if [[ -S "$sock" ]]; then
      return 0
    fi
    sleep 0.1
  done
  return 1
}

check_health() {
  local pid="$1"
  local label="$2"
  local stats cpu rss
  stats="$(ps -o %cpu=,rss= -p "$pid" | tr -s ' ')"
  cpu="$(echo "$stats" | awk '{print $1}')"
  rss="$(echo "$stats" | awk '{print $2}')"
  if python3 - "$cpu" "$rss" <<'PY'
import sys
cpu = float(sys.argv[1])
rss_kb = int(sys.argv[2])
sys.exit(0 if cpu < 15.0 and rss_kb < 358400 else 1)
PY
  then
    pass "$label (CPU ${cpu}%, RSS $((rss / 1024)) MB)"
  else
    fail "$label exceeded threshold (CPU ${cpu}%, RSS $((rss / 1024)) MB)"
  fi
}

echo "=== DOpus Live App E2E Sandbox Suite ==="
echo "App: $APP"

# 1. Pre-flight isolation snapshot
PRE_DEFAULTS_HASH="$(defaults_hash)"
PRE_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
PRE_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

# 2. Bundle integrity checks
echo "1) Bundle & Metadata Integrity"
if [[ -x "$BIN" ]] && codesign --verify --deep --strict "$APP" >/dev/null 2>&1; then
  pass "codesign --verify --deep --strict"
else
  fail "codesign --verify --deep --strict"
  exit 1
fi

if [[ -x "$CLI" ]] && "$CLI" --version >/dev/null 2>&1; then
  pass "bundled helper CLI ($("$CLI" --version))"
else
  fail "bundled helper CLI missing or broken at $CLI"
  exit 1
fi

if [[ -f "$APP/Contents/Resources/DOpus.sdef" ]] && xmllint --noout "$APP/Contents/Resources/DOpus.sdef" >/dev/null 2>&1; then
  pass "DOpus.sdef valid XML"
else
  fail "DOpus.sdef missing or invalid XML"
fi

# 3. Create disposable sandbox & launch real DOpus.app
echo "2) Sandbox Launch & Process Health"
SANDBOX_DIR="$(mktemp -d /tmp/dopus-sandbox-e2e-XXXXXX)"
"$REPO_ROOT/scripts/sandbox-setup.sh" "$SANDBOX_DIR" >/dev/null
SOCK="$SANDBOX_DIR/dopus.sock"

DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$SANDBOX_DIR/left" \
DOPUS_SANDBOX_RIGHT="$SANDBOX_DIR/right" \
DOPUS_IPC_SOCKET="$SOCK" \
  "$BIN" >/dev/null 2>&1 &
APP_PID=$!

if wait_for_socket "$SOCK"; then
  PERM="$(stat -f '%Lp' "$SOCK")"
  if [[ "$PERM" == "600" ]]; then
    pass "IPC socket created with 0600 permissions"
  else
    fail "IPC socket permissions expected 600, got $PERM"
  fi
else
  fail "IPC socket was not created within 8s"
  exit 1
fi

sleep 2
check_health "$APP_PID" "Idle health (default prefs)"

# 4. CLI context & live navigation tests
echo "3) CLI Context & Live Pane Navigation"
if DOPUS_IPC_SOCKET="$SOCK" python3 - "$CLI" "$SANDBOX_DIR" "$SOCK" <<'PY'
import json, subprocess, sys, time

cli, root, sock = sys.argv[1], sys.argv[2], sys.argv[3]
env = {"PATH": "/usr/bin:/bin", "HOME": subprocess.check_output(["sh", "-c", "echo $HOME"]).decode().strip(), "DOPUS_IPC_SOCKET": sock}

def get_ctx():
    out = subprocess.check_output([cli, "context"], env=env).decode()
    return json.loads(out)

ctx = get_ctx()
assert ctx.get("ok") is True, ctx
d = ctx["data"]
assert d["leftPath"] == f"{root}/left", d
assert d["rightPath"] == f"{root}/right", d
assert d["activePane"] == "left", d

subprocess.check_call([cli, "open", f"{root}/compare-a", f"{root}/compare-b", "--select", "same.txt"], env=env)

ok = False
for _ in range(30):
    ctx = get_ctx()
    d = ctx["data"]
    if d["leftPath"] == f"{root}/compare-a" and d["rightPath"] == f"{root}/compare-b" and "same.txt" in d["leftSelected"]:
        ok = True
        break
    time.sleep(0.1)
assert ok, f"Navigation did not settle: {ctx}"

subprocess.check_call([cli, "open", f"{root}/left", f"{root}/right"], env=env)
ok = False
for _ in range(30):
    ctx = get_ctx()
    d = ctx["data"]
    if d["leftPath"] == f"{root}/left" and d["rightPath"] == f"{root}/right":
        ok = True
        break
    time.sleep(0.1)
assert ok, f"Restore navigation did not settle: {ctx}"
PY
then
  pass "dopus context & dopus open (left/right + --select)"
else
  fail "dopus context & dopus open"
fi

# 5. Live MCP Server (all 9 tools) end-to-end tests
echo "4) Live MCP Server (dopus mcp — 9 tools)"
if python3 - "$CLI" "$SANDBOX_DIR" "$SOCK" <<'PY'
import hashlib, json, os, subprocess, sys, time

cli, root, sock = sys.argv[1], sys.argv[2], sys.argv[3]
env = os.environ.copy()
env["DOPUS_IPC_SOCKET"] = sock

proc = subprocess.Popen(
    [cli, "mcp"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    text=True,
    env=env,
)

req_id = 0
def rpc(method, params=None):
    global req_id
    req_id += 1
    msg = {"jsonrpc": "2.0", "id": req_id, "method": method, "params": params or {}}
    proc.stdin.write(json.dumps(msg) + "\n")
    proc.stdin.flush()
    line = proc.stdout.readline()
    assert line, f"No response for {method}"
    return json.loads(line)

def call_tool(name, args=None):
    resp = rpc("tools/call", {"name": name, "arguments": args or {}})
    result = resp["result"]
    assert result.get("isError") is False, f"{name} returned error: {result}"
    return json.loads(result["content"][0]["text"])

try:
    init = rpc("initialize", {
        "protocolVersion": "2024-11-05",
        "capabilities": {},
        "clientInfo": {"name": "e2e", "version": "1.0"},
    })
    assert init["result"]["serverInfo"]["name"] == "dopus", init
    print("  [PASS] MCP initialize")

    tools = {t["name"] for t in rpc("tools/list")["result"]["tools"]}
    expected = {
        "dopus_get_context",
        "dopus_navigate",
        "dopus_compare",
        "dopus_search",
        "dopus_inspect",
        "dopus_archive",
        "dopus_batch_rename_preview",
        "dopus_transfer",
        "dopus_quicklook",
    }
    assert expected.issubset(tools), f"Missing tools: {expected - tools}"
    print(f"  [PASS] MCP tools/list ({len(tools)} tools)")

    ctx = call_tool("dopus_get_context")
    assert ctx["ok"] is True and ctx["data"]["leftPath"] == f"{root}/left", ctx
    print("  [PASS] MCP dopus_get_context")

    # Navigate via MCP
    nav = call_tool("dopus_navigate", {"pane": "right", "path": f"{root}/right"})
    assert nav["ok"] is True, nav
    print("  [PASS] MCP dopus_navigate")

    # Transfer COPY with rename conflict policy via running DOpus OperationsQueue
    copy_resp = call_tool("dopus_transfer", {
        "mode": "copy",
        "sources": [f"{root}/left/readme.txt", f"{root}/left/conflict.txt"],
        "destination": f"{root}/right",
        "policy": "rename",
    })
    assert copy_resp["ok"] is True, copy_resp
    deadline = time.time() + 5.0
    while time.time() < deadline:
        if os.path.exists(f"{root}/right/readme.txt") and os.path.exists(f"{root}/right/conflict (1).txt"):
            break
        time.sleep(0.1)
    assert os.path.exists(f"{root}/right/readme.txt"), "copied readme.txt missing"
    assert os.path.exists(f"{root}/right/conflict (1).txt"), "renamed conflict (1).txt missing"
    assert "right version" in open(f"{root}/right/conflict.txt").read(), "original conflict.txt overwritten!"
    print("  [PASS] MCP dopus_transfer (copy + conflict rename)")

    # Transfer MOVE via running DOpus OperationsQueue
    move_resp = call_tool("dopus_transfer", {
        "mode": "move",
        "sources": [f"{root}/left/move-me.txt"],
        "destination": f"{root}/right/transfer-dest",
        "policy": "rename",
    })
    assert move_resp["ok"] is True, move_resp
    deadline = time.time() + 5.0
    while time.time() < deadline:
        if os.path.exists(f"{root}/right/transfer-dest/move-me.txt") and not os.path.exists(f"{root}/left/move-me.txt"):
            break
        time.sleep(0.1)
    assert os.path.exists(f"{root}/right/transfer-dest/move-me.txt"), "moved file missing at dest"
    assert not os.path.exists(f"{root}/left/move-me.txt"), "moved source still exists"
    print("  [PASS] MCP dopus_transfer (move)")

    # Compare with SHA-256 verification
    cmp_rows = {r["name"]: r["status"] for r in call_tool("dopus_compare", {
        "left": f"{root}/compare-a",
        "right": f"{root}/compare-b",
        "checksum": True,
    })}
    assert cmp_rows["same.txt"] == "identical", cmp_rows
    assert cmp_rows["only-left.txt"] == "leftOnly", cmp_rows
    assert cmp_rows["only-right.txt"] == "rightOnly", cmp_rows
    assert cmp_rows["diff-content.txt"] == "different", cmp_rows
    assert cmp_rows["newer.txt"] != "identical", cmp_rows
    print("  [PASS] MCP dopus_compare (SHA-256 checksum)")

    # Inspect binary hash, xattrs, and recursive folder size
    bin_info = call_tool("dopus_inspect", {"path": f"{root}/left/binary.bin", "hashes": True})
    expected_sha = hashlib.sha256(open(f"{root}/left/binary.bin", "rb").read()).hexdigest()
    assert bin_info["sha256"] == expected_sha, (bin_info["sha256"], expected_sha)
    tag_info = call_tool("dopus_inspect", {"path": f"{root}/left/tagged.txt"})
    assert "com.dopus.sandbox.test" in tag_info["extendedAttributes"], tag_info
    dir_info = call_tool("dopus_inspect", {"path": f"{root}/left/nested"})
    assert dir_info["isDirectory"] is True and dir_info.get("itemCount") == 2 and dir_info.get("size") == 51, dir_info
    print("  [PASS] MCP dopus_inspect (hash, xattrs, folder size)")

    # Content search
    hits = call_tool("dopus_search", {
        "query": "DOPUS_SANDBOX_NEEDLE_42",
        "scope": f"{root}/left",
        "mode": "content",
    })
    assert any(h["path"].endswith("/readme.txt") for h in hits), hits
    print("  [PASS] MCP dopus_search (content)")

    # Archive create / list / extract
    arc_path = f"{root}/right/created.zip"
    call_tool("dopus_archive", {
        "operation": "create",
        "archive_path": arc_path,
        "sources": [f"{root}/left/readme.txt", f"{root}/left/notes.md"],
    })
    listed = call_tool("dopus_archive", {"operation": "list", "archive_path": arc_path})
    names = [e["name"] for e in listed]
    assert "readme.txt" in names and "notes.md" in names, listed
    call_tool("dopus_archive", {
        "operation": "extract",
        "archive_path": arc_path,
        "destination": f"{root}/right/extract-dest",
    })
    assert open(f"{root}/right/extract-dest/readme.txt", "rb").read() == open(f"{root}/left/readme.txt", "rb").read()
    print("  [PASS] MCP dopus_archive (create / list / extract)")

    # Batch rename preview (must NOT touch files on disk)
    preview = call_tool("dopus_batch_rename_preview", {
        "paths": [f"{root}/left/rename-set/IMG_001.txt", f"{root}/left/rename-set/IMG_002.txt"],
        "pattern": "shot_[C]",
    })
    proposed = [p["proposed"] for p in preview]
    assert proposed == ["shot_01.txt", "shot_02.txt"], preview
    assert os.path.exists(f"{root}/left/rename-set/IMG_001.txt"), "preview mutated disk!"
    print("  [PASS] MCP dopus_batch_rename_preview (dry-run)")

    # Quick Look toggle
    ql = call_tool("dopus_quicklook", {"paths": [f"{root}/left/sample.png"]})
    assert ql["ok"] is True, ql
    print("  [PASS] MCP dopus_quicklook")
finally:
    proc.stdin.close()
    proc.wait(timeout=5)
PY
then
  pass "MCP end-to-end suite completed"
else
  fail "MCP end-to-end suite failed"
fi

# 6. Spotlight CLI search & live AppleScript probe
echo "5) CLI Search & AppleScript Probes"
if DOPUS_IPC_SOCKET="$SOCK" "$CLI" search "readme.txt" --in "$SANDBOX_DIR/left" --mode spotlight >/dev/null 2>&1; then
  pass "dopus search (Spotlight mode returns without hanging)"
else
  fail "dopus search (Spotlight mode) failed"
fi

if osascript -e "tell application \"$APP\" to navigate to (POSIX file \"$SANDBOX_DIR/compare-a\") pane 1" >/dev/null 2>&1 && \
   sleep 0.4 && \
   DOPUS_IPC_SOCKET="$SOCK" "$CLI" context | python3 -c "import json,sys; d=json.load(sys.stdin)['data']; assert d['leftPath']=='$SANDBOX_DIR/compare-a', d"; then
  pass "AppleScript navigate command executed in live DOpus.app"
  DOPUS_IPC_SOCKET="$SOCK" "$CLI" open "$SANDBOX_DIR/left" "$SANDBOX_DIR/right" >/dev/null 2>&1 || true
else
  fail "AppleScript navigate command failed"
fi

# 7. Live UI sheet triggers & post-UI health check
echo "6) Live UI Sheet Triggers"
if DOPUS_IPC_SOCKET="$SOCK" "$CLI" compare "$SANDBOX_DIR/compare-a" "$SANDBOX_DIR/compare-b" --ui >/dev/null && \
   sleep 0.4 && \
   DOPUS_IPC_SOCKET="$SOCK" "$CLI" inspect "$SANDBOX_DIR/left/readme.txt" --ui >/dev/null && \
   sleep 0.4 && \
   DOPUS_IPC_SOCKET="$SOCK" "$CLI" rename-preview "$SANDBOX_DIR/left/rename-set/IMG_001.txt" "$SANDBOX_DIR/left/rename-set/IMG_002.txt" --ui >/dev/null && \
   sleep 2.5 && \
   DOPUS_IPC_SOCKET="$SOCK" "$CLI" context >/dev/null; then
  pass "Compare, Inspector, and Batch Rename UI sheets opened cleanly"
else
  fail "UI sheet trigger check failed"
fi
check_health "$APP_PID" "Post-UI health check"

# 7. Menu bar status item smoke test
echo "6) Menu Bar Status Item Check"
stop_app
SOCK2="$SANDBOX_DIR/dopus-mb.sock"
DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$SANDBOX_DIR/left" \
DOPUS_SANDBOX_RIGHT="$SANDBOX_DIR/right" \
DOPUS_IPC_SOCKET="$SOCK2" \
  "$BIN" -settings.showMenuBarExtra YES >/dev/null 2>&1 &
APP_PID=$!

if wait_for_socket "$SOCK2"; then
  sleep 2
  check_health "$APP_PID" "Idle health (menu bar icon ON)"
  if DOPUS_IPC_SOCKET="$SOCK2" "$CLI" context >/dev/null; then
    pass "IPC responsive with menu bar icon ON"
  else
    fail "IPC unresponsive with menu bar icon ON"
  fi
else
  fail "Menu bar test instance failed to create IPC socket"
fi
stop_app

# 8. Strict isolation checks (nothing real was touched!)
echo "7) Strict Isolation Checks"
POST_DEFAULTS_HASH="$(defaults_hash)"
POST_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
POST_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

if [[ "$PRE_DEFAULTS_HASH" == "$POST_DEFAULTS_HASH" ]]; then
  pass "Real UserDefaults (com.rvandlik.dopus) unchanged"
else
  fail "Real UserDefaults changed during sandbox run!"
fi

if [[ "$PRE_ICLOUD_MTIME" == "$POST_ICLOUD_MTIME" ]]; then
  pass "Real iCloud dopus-settings.json unchanged"
else
  fail "Real iCloud dopus-settings.json mtime changed ($PRE_ICLOUD_MTIME -> $POST_ICLOUD_MTIME)"
fi

if [[ "$PRE_SOCKET_MTIME" == "$POST_SOCKET_MTIME" ]]; then
  pass "Real ~/Library/Caches/DOpus/dopus.sock untouched"
else
  fail "Real ~/Library/Caches/DOpus/dopus.sock was modified ($PRE_SOCKET_MTIME -> $POST_SOCKET_MTIME)"
fi

echo ""
echo "=== Summary: $PASS_COUNT passed, $FAIL_COUNT failed ==="
[[ "$FAIL_COUNT" -eq 0 ]]

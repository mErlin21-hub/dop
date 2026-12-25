#!/usr/bin/env bash
# Phase 3: Non-destructive macOS App Sandbox (com.apple.security.app-sandbox) audit.
# Builds a separate sandbox-entitled bundle (com.rvandlik.dopus.sandbox-audit) in
# ~/Library/Caches/DOpus/Distribution/ and probes what works vs what macOS blocks.
# Never modifies /Applications/DOpus.app, real user files, UserDefaults, or iCloud sync.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$HOME/Library/Caches/DOpus/build}"
DIST_DIR="${DIST_DIR:-$HOME/Library/Caches/DOpus/Distribution}"
SANDBOX_BUNDLE_ID="com.rvandlik.dopus.sandbox-audit"
SB_APP="$DIST_DIR/DOpus-Sandboxed.app"
SB_CONTENTS="$SB_APP/Contents"
SB_BIN="$SB_CONTENTS/MacOS/DOpus"
SB_CLI="$SB_CONTENTS/Helpers/dopus"
ENTITLEMENTS="$REPO_ROOT/scripts/sandbox-audit.entitlements"
UNSANDBOXED_CLI=""

CONTAINER_ROOT="$HOME/Library/Containers/$SANDBOX_BUNDLE_ID"
CONTAINER_TMP="$CONTAINER_ROOT/Data/tmp"
REAL_ICLOUD_FILE="$HOME/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json"
REAL_SOCKET="$HOME/Library/Caches/DOpus/dopus.sock"

OUTSIDE_DIR=""
APP_PID=""
ALLOWED=0
BLOCKED=0
ERRORS=0

allowed() {
  ALLOWED=$((ALLOWED + 1))
  printf '  [ALLOWED]           %s\n' "$1"
}

blocked() {
  BLOCKED=$((BLOCKED + 1))
  printf '  [BLOCKED BY SANDBOX] %s\n' "$1"
}

audit_error() {
  ERRORS=$((ERRORS + 1))
  printf '  [ERROR]             %s\n' "$1" >&2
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
  if [[ -n "$OUTSIDE_DIR" && -d "$OUTSIDE_DIR" ]]; then
    rm -rf "$OUTSIDE_DIR"
  fi
  if [[ -d "$CONTAINER_TMP" ]]; then
    rm -rf "$CONTAINER_TMP/in" "$CONTAINER_TMP/cmp-a" "$CONTAINER_TMP/cmp-b" "$CONTAINER_TMP/s.sock" 2>/dev/null || true
  fi
  rm -rf "$SB_APP"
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

echo "=== DOpus Phase 3: macOS App Sandbox Audit ==="

# 1. Pre-flight isolation snapshot
PRE_DEFAULTS_HASH="$(defaults_hash)"
PRE_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
PRE_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

# 2. Ensure Release binaries exist & build sandbox-entitled audit bundle
BIN_DIR="$(swift build --scratch-path "$BUILD_DIR" -c release --show-bin-path)"
if [[ ! -x "$BIN_DIR/DOpus" || ! -x "$BIN_DIR/dopus-cli" ]]; then
  echo "Building release binaries..."
  swift build --scratch-path "$BUILD_DIR" -c release
fi
UNSANDBOXED_CLI="$BIN_DIR/dopus-cli"

echo "1) Building & Signing Sandbox-Entitled Audit Bundle"
rm -rf "$SB_APP"
rm -rf "$CONTAINER_TMP/in" "$CONTAINER_TMP/cmp-a" "$CONTAINER_TMP/cmp-b" "$CONTAINER_TMP/s.sock" 2>/dev/null || true
mkdir -p "$SB_CONTENTS/MacOS" "$SB_CONTENTS/Helpers" "$SB_CONTENTS/Resources/en.lproj"
cp "$BIN_DIR/DOpus" "$SB_BIN"
cp "$BIN_DIR/dopus-cli" "$SB_CLI"
cp "$REPO_ROOT/scripts/Info.plist" "$SB_CONTENTS/Info.plist"
cp "$REPO_ROOT/Resources/AppIcon.icns" "$SB_CONTENTS/Resources/AppIcon.icns"
cp "$REPO_ROOT/Resources/DOpus.sdef" "$SB_CONTENTS/Resources/DOpus.sdef"
xcrun xcstringstool compile "$REPO_ROOT/Resources/Localizable.xcstrings" --output-directory "$SB_CONTENTS/Resources"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $SANDBOX_BUNDLE_ID" "$SB_CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName DOpus-Sandboxed" "$SB_CONTENTS/Info.plist"
xattr -cr "$SB_APP"

codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign - "$SB_CLI"
codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign - "$SB_APP"
codesign --verify --deep --strict "$SB_APP"

if codesign -d --entitlements - "$SB_APP" 2>&1 | grep -q "com.apple.security.app-sandbox"; then
  allowed "Signed with com.apple.security.app-sandbox ($SANDBOX_BUNDLE_ID)"
else
  audit_error "Sandbox entitlement missing after signing"
  exit 1
fi

# 3. Prepare invented fixtures inside and outside container
mkdir -p "$CONTAINER_TMP/in/extract" "$CONTAINER_TMP/cmp-a" "$CONTAINER_TMP/cmp-b"
OUTSIDE_DIR="$(mktemp -d /tmp/dopus-app-sandbox-outside-XXXXXX)"

printf 'sandbox fixture text\nNEEDLE_SB_99\n' >"$CONTAINER_TMP/in/readme.txt"
printf 'alpha\n' >"$CONTAINER_TMP/cmp-a/same.txt"
printf 'alpha\n' >"$CONTAINER_TMP/cmp-b/same.txt"
printf 'only-left\n' >"$CONTAINER_TMP/cmp-a/only.txt"
printf 'outside invented file\n' >"$OUTSIDE_DIR/outside.txt"
(
  cd "$CONTAINER_TMP/in"
  zip -qr "$CONTAINER_TMP/in/sample.zip" readme.txt
  tar -czf "$CONTAINER_TMP/in/sample.tar.gz" readme.txt
)

# Check sun_path length limit (104 bytes on macOS)
IN_SOCK="$CONTAINER_TMP/s.sock"
OUT_SOCK="$OUTSIDE_DIR/out.sock"
echo "2) Live App Launch & IPC Socket Probes"
echo "   Container socket path (${#IN_SOCK} bytes): $IN_SOCK"

DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$CONTAINER_TMP/in" \
DOPUS_SANDBOX_RIGHT="$CONTAINER_TMP/in" \
DOPUS_IPC_SOCKET="$IN_SOCK" \
  "$SB_BIN" >/tmp/dopus-sb-app.log 2>&1 &
APP_PID=$!

SOCK_OK=0
for _ in $(seq 1 50); do
  if ! kill -0 "$APP_PID" 2>/dev/null; then
    break
  fi
  if [[ -S "$IN_SOCK" ]]; then
    SOCK_OK=1
    break
  fi
  sleep 0.1
done

if ! kill -0 "$APP_PID" 2>/dev/null; then
  audit_error "Sandboxed DOpus.app exited/crashed on launch (see /tmp/dopus-sb-app.log)"
  cat /tmp/dopus-sb-app.log >&2 || true
elif [[ "$SOCK_OK" -eq 1 ]]; then
  sleep 1.5
  STATS="$(ps -o %cpu=,rss= -p "$APP_PID" | tr -s ' ')"
  CPU="$(echo "$STATS" | awk '{print $1}')"
  RSS="$(echo "$STATS" | awk '{print $2}')"
  allowed "Sandboxed app launch + container IPC socket (CPU ${CPU}%, RSS $((RSS / 1024)) MB)"
  if [[ -x "$UNSANDBOXED_CLI" ]] && DOPUS_IPC_SOCKET="$IN_SOCK" "$UNSANDBOXED_CLI" context >/dev/null 2>&1; then
    allowed "External CLI talking to sandboxed container socket"
  else
    blocked "External CLI cannot communicate with sandboxed container socket"
  fi
else
  blocked "Binding IPC socket inside container tmp failed"
fi
stop_app
rm -f /tmp/dopus-sb-app.log

# Probe IPC socket OUTSIDE container
DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$CONTAINER_TMP/in" \
DOPUS_SANDBOX_RIGHT="$CONTAINER_TMP/in" \
DOPUS_IPC_SOCKET="$OUT_SOCK" \
  "$SB_BIN" >/dev/null 2>&1 &
APP_PID=$!
sleep 2.5
if [[ -S "$OUT_SOCK" ]]; then
  allowed "Binding IPC socket outside container (/tmp/.../out.sock)"
else
  blocked "Binding IPC socket outside container (/tmp/.../out.sock)"
fi
stop_app

# 4. Probe live sandboxed app filesystem access via IPC transfer (inside container vs outside /tmp)
echo "3) Sandboxed App Live Filesystem & Transfer Probes"
rm -f "$IN_SOCK"
DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$CONTAINER_TMP/in" \
DOPUS_SANDBOX_RIGHT="$CONTAINER_TMP/in" \
DOPUS_IPC_SOCKET="$IN_SOCK" \
  "$SB_BIN" >/dev/null 2>&1 &
APP_PID=$!

for _ in $(seq 1 50); do
  [[ -S "$IN_SOCK" ]] && break
  sleep 0.1
done

if [[ -x "$UNSANDBOXED_CLI" && -S "$IN_SOCK" ]]; then
  run_sandbox_copy_probe() {
    local src="$1"
    local dst_dir="$2"
    local base
    base="$(basename "$src")"
    rm -f "$dst_dir/$base"
    python3 - "$IN_SOCK" "$src" "$dst_dir" <<'PY'
import json, os, socket, sys, time
sock_path, src, dst_dir = sys.argv[1:]
req = {
    "id": "probe-1",
    "action": "queueTransfer",
    "params": {"mode": "copy", "destination": dst_dir, "policy": "overwrite"},
    "paths": [src],
}
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(3.0)
s.connect(sock_path)
s.sendall((json.dumps(req) + "\n").encode())
resp = json.loads(s.recv(65536).decode().strip())
s.close()
if not resp.get("ok"):
    print("BLOCKED")
    sys.exit(0)
dst = os.path.join(dst_dir, os.path.basename(src))
for _ in range(25):
    if os.path.exists(dst):
        print("OK")
        sys.exit(0)
    time.sleep(0.1)
print("BLOCKED")
PY
  }

  IN_RES="$(run_sandbox_copy_probe "$CONTAINER_TMP/in/readme.txt" "$CONTAINER_TMP/in/extract")"
  if [[ "$IN_RES" == "OK" ]]; then
    allowed "Live copy inside sandbox container (OperationsQueue)"
  else
    blocked "Live copy inside sandbox container (OperationsQueue)"
  fi

  OUT_RES="$(run_sandbox_copy_probe "$OUTSIDE_DIR/outside.txt" "$CONTAINER_TMP/in/extract")"
  if [[ "$OUT_RES" == "OK" ]]; then
    allowed "Live copy from unselected /tmp path into container"
  else
    blocked "Live copy from unselected /tmp path — requires NSOpenPanel/security-scoped bookmark"
  fi

  if [[ -e "$REAL_ICLOUD_FILE" ]]; then
    ICLOUD_RES="$(run_sandbox_copy_probe "$REAL_ICLOUD_FILE" "$CONTAINER_TMP/in/extract")"
    rm -f "$CONTAINER_TMP/in/extract/$(basename "$REAL_ICLOUD_FILE")"
    if [[ "$ICLOUD_RES" == "OK" ]]; then
      allowed "Direct iCloud Drive dopus-settings.json read"
    else
      blocked "Direct iCloud Drive dopus-settings.json read — requires ubiquity container or NSUbiquitousKeyValueStore"
    fi
  fi
fi
stop_app

# 5. Standalone CLI helper behavior when signed with app-sandbox (without inherit)
echo "4) Standalone Helper CLI Probe"
CLI_STATUS=0
"$SB_CLI" --version >/dev/null 2>&1 || CLI_STATUS=$?
if [[ "$CLI_STATUS" -eq 0 ]]; then
  allowed "Standalone Contents/Helpers/dopus runs with app-sandbox entitlement"
else
  blocked "Standalone Contents/Helpers/dopus trapped by libsystem_secinit (exit $CLI_STATUS) — MAS builds need com.apple.security.inherit or separate non-MAS CLI"
fi

# 6. Strict isolation verification
echo "5) Strict Isolation Verification"
POST_DEFAULTS_HASH="$(defaults_hash)"
POST_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
POST_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

if [[ "$PRE_DEFAULTS_HASH" != "$POST_DEFAULTS_HASH" ]]; then
  audit_error "Real UserDefaults (com.rvandlik.dopus) changed!"
fi
if [[ "$PRE_ICLOUD_MTIME" != "$POST_ICLOUD_MTIME" ]]; then
  audit_error "Real iCloud dopus-settings.json mtime changed!"
fi
if [[ "$PRE_SOCKET_MTIME" != "$POST_SOCKET_MTIME" ]]; then
  audit_error "Real ~/Library/Caches/DOpus/dopus.sock was modified!"
fi

if [[ "$ERRORS" -eq 0 ]]; then
  echo "  [PASS] Real UserDefaults, iCloud settings, and real dopus.sock untouched"
fi

echo ""
echo "=== App Sandbox Audit Summary: $ALLOWED allowed, $BLOCKED blocked by sandbox, $ERRORS errors ==="
[[ "$ERRORS" -eq 0 ]]

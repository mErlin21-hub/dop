#!/usr/bin/env bash
# Runs the macOS XCUITest suite (real GUI clicks & keystrokes) against DOpus.app
# inside a disposable /tmp sandbox using invented files only.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="/Applications/DOpus.app"
DERIVED_DATA="$HOME/Library/Caches/DOpus/UITestsDerivedData"
REAL_ICLOUD_FILE="$HOME/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json"
REAL_SOCKET="$HOME/Library/Caches/DOpus/dopus.sock"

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

if [[ ! -d "$APP" ]]; then
  echo "DOpus.app not found at $APP (run 'make install' first or pass --app)." >&2
  exit 1
fi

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

PRE_DEFAULTS_HASH="$(defaults_hash)"
PRE_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
PRE_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

echo "=== DOpus XCUITest Suite (Real GUI Clicks & Keystrokes) ==="
echo "App: $APP"

set +e
LOG_FILE="$(mktemp /tmp/dopus-uitest-log-XXXXXX)"
xcodebuild test \
  -project "$REPO_ROOT/UITests/DOpusUITests.xcodeproj" \
  -scheme DOpusUITests \
  -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath "$DERIVED_DATA" \
  DOPUS_TEST_APP="$APP" \
  DOPUS_REPO_ROOT="$REPO_ROOT" \
  2>&1 | tee "$LOG_FILE"
STATUS=${PIPESTATUS[0]}
set -e

if [[ "$STATUS" -ne 0 ]]; then
  if grep -qiE "DevToolsSecurity|developer mode|authorization" "$LOG_FILE"; then
    echo ""
    echo "Hint: macOS Developer Mode / DevToolsSecurity appears to be disabled."
    echo "Enable it once in Terminal with:"
    echo "  sudo DevToolsSecurity -enable"
    echo "Then re-run: make ui-test"
  fi
  rm -f "$LOG_FILE"
  exit "$STATUS"
fi
rm -f "$LOG_FILE"

POST_DEFAULTS_HASH="$(defaults_hash)"
POST_ICLOUD_MTIME="$(file_mtime "$REAL_ICLOUD_FILE")"
POST_SOCKET_MTIME="$(file_mtime "$REAL_SOCKET")"

ISOLATION_OK=1
if [[ "$PRE_DEFAULTS_HASH" != "$POST_DEFAULTS_HASH" ]]; then
  echo "  [FAIL] Real UserDefaults (com.rvandlik.dopus) changed!" >&2
  ISOLATION_OK=0
fi
if [[ "$PRE_ICLOUD_MTIME" != "$POST_ICLOUD_MTIME" ]]; then
  echo "  [FAIL] Real iCloud dopus-settings.json mtime changed!" >&2
  ISOLATION_OK=0
fi
if [[ "$PRE_SOCKET_MTIME" != "$POST_SOCKET_MTIME" ]]; then
  echo "  [FAIL] Real ~/Library/Caches/DOpus/dopus.sock was modified!" >&2
  ISOLATION_OK=0
fi

if [[ "$ISOLATION_OK" -eq 1 ]]; then
  echo "  [PASS] Strict isolation verified (UserDefaults, iCloud sync, and real socket untouched)"
  exit 0
else
  exit 1
fi

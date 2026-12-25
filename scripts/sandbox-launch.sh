#!/usr/bin/env bash
# Launches the real DOpus.app inside an isolated disposable sandbox using invented files only.
# Never touches real user files, saved pane paths, window frame, or iCloud dopus-settings.json.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="/Applications/DOpus.app"
KEEP=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP="$2"
      shift 2
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--app /path/to/DOpus.app] [--keep]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if [[ ! -x "$APP/Contents/MacOS/DOpus" ]]; then
  echo "DOpus.app not found at $APP (run 'make install' first or pass --app)." >&2
  exit 1
fi

SANDBOX_DIR="/tmp/dopus-sandbox-interactive"
rm -rf "$SANDBOX_DIR"
"$REPO_ROOT/scripts/sandbox-setup.sh" "$SANDBOX_DIR"

SOCKET_PATH="$SANDBOX_DIR/dopus.sock"

cleanup() {
  if [[ "$KEEP" -eq 0 ]]; then
    rm -rf "$SANDBOX_DIR"
    echo "Cleaned up sandbox: $SANDBOX_DIR"
  else
    echo "Kept sandbox at: $SANDBOX_DIR"
  fi
}
trap cleanup EXIT

cat <<EOF

DOpus Interactive Sandbox Ready
  App:        $APP
  Left pane:  $SANDBOX_DIR/left
  Right pane: $SANDBOX_DIR/right
  Compare:    $SANDBOX_DIR/compare-a  <->  $SANDBOX_DIR/compare-b
  IPC socket: $SOCKET_PATH

Try from another terminal:
  DOPUS_IPC_SOCKET="$SOCKET_PATH" "$APP/Contents/Helpers/dopus" context
  DOPUS_IPC_SOCKET="$SOCKET_PATH" "$APP/Contents/Helpers/dopus" compare "$SANDBOX_DIR/compare-a" "$SANDBOX_DIR/compare-b" --checksum --ui

Close the DOpus window (or press Ctrl+C) to exit and clean up.

EOF

DOPUS_SANDBOX_MODE=1 \
DOPUS_SANDBOX_LEFT="$SANDBOX_DIR/left" \
DOPUS_SANDBOX_RIGHT="$SANDBOX_DIR/right" \
DOPUS_IPC_SOCKET="$SOCKET_PATH" \
  "$APP/Contents/MacOS/DOpus"

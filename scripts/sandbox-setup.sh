#!/usr/bin/env bash
# Generates a disposable tree of invented files and folders for DOpus sandbox testing.
# Never reads or copies any real user files.
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <sandbox-root-dir>" >&2
  exit 2
fi

ROOT="$1"
mkdir -p "$ROOT"
ROOT="$(cd "$ROOT" && pwd)"

LEFT="$ROOT/left"
RIGHT="$ROOT/right"
CMP_A="$ROOT/compare-a"
CMP_B="$ROOT/compare-b"

rm -rf "$LEFT" "$RIGHT" "$CMP_A" "$CMP_B"
mkdir -p \
  "$LEFT/nested/alpha" \
  "$LEFT/nested/beta" \
  "$LEFT/rename-set" \
  "$LEFT/sample-repo" \
  "$RIGHT/transfer-dest" \
  "$RIGHT/extract-dest" \
  "$CMP_A" \
  "$CMP_B"

# --- Left pane fixtures ---

cat >"$LEFT/readme.txt" <<'EOF'
DOpus Sandbox Fixture
Line 2: Completely invented test data.
Line 3: Search needle -> DOPUS_SANDBOX_NEEDLE_42
Line 4: Safe to copy, move, archive, inspect, or delete.
EOF

cat >"$LEFT/notes.md" <<'EOF'
# Invented Notes

UTF-8 samples: café, naïve, résumé, 日本語.
EOF

# Tiny valid 1x1 PNG image + deterministic 512-byte binary file
python3 - "$LEFT/sample.png" "$LEFT/binary.bin" <<'PY'
import base64, sys

png_b64 = (
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8"
    "/w8AAusB9Y9k5lQAAAAASUVORK5CYII="
)
with open(sys.argv[1], "wb") as f:
    f.write(base64.b64decode(png_b64))

with open(sys.argv[2], "wb") as f:
    f.write(bytes(i % 256 for i in range(512)))
PY

# Hidden dotfile & symlink
printf 'secret invented dotfile\n' >"$LEFT/.hidden-secret"
ln -sf readme.txt "$LEFT/link-to-readme.txt"

# Nested folders for recursive folder size & item count tests
printf 'alpha document one\n' >"$LEFT/nested/alpha/doc1.txt"
printf 'beta document two (longer text)\n' >"$LEFT/nested/beta/doc2.txt"

# File with Finder tags (Red, Blue) and a custom extended attribute
printf 'invented tagged file\n' >"$LEFT/tagged.txt"
python3 - "$LEFT/tagged.txt" <<'PY'
import os, plistlib, subprocess, sys
path = sys.argv[1]
tag_plist = plistlib.dumps(["Red", "Blue"], fmt=plistlib.FMT_BINARY)
subprocess.run(["xattr", "-wx", "com.apple.metadata:_kMDItemUserTags", tag_plist.hex(), path], check=True)
subprocess.run(["xattr", "-w", "com.dopus.sandbox.test", "hello", path], check=True)
PY

# Conflict & move files
printf 'left version of conflict file\n' >"$LEFT/conflict.txt"
printf 'invented file for move test\n' >"$LEFT/move-me.txt"

# Batch rename fixture set
printf 'img 1\n' >"$LEFT/rename-set/IMG_001.txt"
printf 'img 2\n' >"$LEFT/rename-set/IMG_002.txt"
printf 'copy\n'  >"$LEFT/rename-set/photo copy.txt"
printf 'short\n' >"$LEFT/rename-set/a.txt"

# Local mini Git repository (no remote, invented identity)
(
  cd "$LEFT/sample-repo"
  git init -q
  git config user.name "DOpus Sandbox"
  git config user.email "sandbox@example.invalid"
  printf 'tracked line\n' >tracked.txt
  printf 'original line\n' >modified.txt
  git add tracked.txt modified.txt
  git -c core.logAllRefUpdates=false commit -q -m "Initial sandbox commit"
  printf 'edited line\n' >>modified.txt
  printf 'staged line\n' >staged.txt
  git add staged.txt
  printf 'untracked line\n' >untracked.txt
)

# Invented .zip and .tar.gz archives
ARCHIVE_SRC="$ROOT/.archive-src"
mkdir -p "$ARCHIVE_SRC/inside"
printf 'hello from inside the archive\n' >"$ARCHIVE_SRC/inside/hello.txt"
printf '{"invented": true, "count": 3}\n' >"$ARCHIVE_SRC/inside/data.json"
(
  cd "$ARCHIVE_SRC"
  zip -qr "$LEFT/bundle.zip" inside
  tar -czf "$LEFT/bundle.tar.gz" inside
)
rm -rf "$ARCHIVE_SRC"

# --- Right pane fixtures ---

printf 'right version of conflict file\n' >"$RIGHT/conflict.txt"
printf 'only present in right pane\n' >"$RIGHT/only-in-right.txt"

# --- Compare & Sync fixture directories ---

printf 'identical content in both panes\n' >"$CMP_A/same.txt"
cp "$CMP_A/same.txt" "$CMP_B/same.txt"

printf 'only on left side\n' >"$CMP_A/only-left.txt"
printf 'only on right side\n' >"$CMP_B/only-right.txt"

# Same length (16 bytes) and identical timestamp, different contents -> tests SHA-256 verification
printf 'AAAAAAAAAAAAAAAA' >"$CMP_A/diff-content.txt"
printf 'BBBBBBBBBBBBBBBB' >"$CMP_B/diff-content.txt"
touch -t 202601011200 "$CMP_A/diff-content.txt" "$CMP_B/diff-content.txt"

printf 'old\n' >"$CMP_A/newer.txt"
printf 'newer and larger content\n' >"$CMP_B/newer.txt"
touch -t 202501011200 "$CMP_A/newer.txt"
touch -t 202606011200 "$CMP_B/newer.txt"

echo "Sandbox fixtures created at: $ROOT"

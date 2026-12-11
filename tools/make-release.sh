#!/bin/bash
# Makes a 24mac release from the master kit folder: the zip friends download, and latest.json, which
# 24mac.app reads to find updates. Both files go on a GitHub release tagged v<VERSION>.
#
# Usage: ./make-release.sh <VERSION> "<what's new, one or two sentences>" [owner/repo]
#   VERSION: by date, e.g. "26.12.10 r1" (the second release that day: r2); old style 0.2.7 still works.
#   owner/repo: the GitHub project (default: the kit's UPDATE_SOURCE file).
#   RELEASE_BASE=http://127.0.0.1:8765/ ./make-release.sh ...  makes a release for a local test server.
# Output: kit/releases/v<VERSION>/24mac-v<VERSION>.zip and latest.json
set -euo pipefail
KIT="${KIT_DIR:-/Volumes/DOCK_NVME/24mac-v0.1}"   # KIT_DIR=<copy> for test releases
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VER="${1:?usage: make-release.sh VERSION \"notes\" [owner/repo]}"
# releases are named by date: "26.12.10 r1" (or 26.12.10-r1); the second one that day is r2.
# VERSION and latest.json hold 26.12.10.1 so launchers compare it as numbers; tag and zip use 26.12.10-r1.
if [[ "$VER" =~ ^([0-9]+\.[0-9]+\.[0-9]+)[\ -]?r([0-9]+)$ ]]; then
  VER="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
fi
NAME="$VER"
if [[ "$VER" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\.([0-9]+)$ ]]; then NAME="${BASH_REMATCH[1]}-r${BASH_REMATCH[2]}"; fi
NOTES="${2:?usage: make-release.sh VERSION \"notes\" [owner/repo]}"
REPO="${3:-$(cat "$KIT/UPDATE_SOURCE" 2>/dev/null || true)}"
[[ "$VER" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { echo "VERSION must look like 0.2 or 1.0.1"; exit 1; }
if [ -z "${RELEASE_BASE:-}" ]; then
  [[ "$REPO" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] || { echo "need the GitHub project as owner/repo (or in $KIT/UPDATE_SOURCE)"; exit 1; }
fi
SIGN="$HERE/signing/24mac-sign"; KEY="$HERE/signing/update-signing-key.private"
[ -x "$SIGN" ] && [ -f "$KEY" ] || { echo "STOP: the signing key is missing ($KEY). Restore it from your backup."; exit 1; }
grep -q "$(cat "$HERE/signing/update-signing-key.public")" "$HERE/app-src/main.swift" || { echo "STOP: main.swift has a different public key"; exit 1; }
ZIP="24mac-v$NAME.zip"
OUT="$HERE/releases/v$NAME"
URL="${RELEASE_BASE:-https://github.com/$REPO/releases/download/v$NAME/}"
[[ "$URL" == */ ]] || URL="$URL/"
URL="$URL$ZIP"

# the kit says which version it is and where its updates come from
echo "$VER" > "$KIT/VERSION"
[ -n "$REPO" ] && echo "$REPO" > "$KIT/UPDATE_SOURCE"
"$HERE/app-src/build-app.sh" "$KIT" >/dev/null   # puts the version into 24mac.app's Info.plist
cp "$HERE/app-src/main.swift" "$HERE/app-src/build-app.sh" "$HERE/app-src/CHANGELOG.txt" "$KIT/source/app/"

rm -rf "${OUT:?}"; mkdir -p "$OUT/stage"
# a clean copy: never anything made by setup or play (game build, logs, paths)
rsync -a --exclude '.DS_Store' --exclude 'eboot.app' --exclude 'build' --exclude 'logs' --exclude 'reports' --exclude 'setup.log' \
  --exclude '.game-folder' --exclude '.engine-mode' --exclude '.engine-built' --exclude '.update' --exclude '.update-rebuild' \
  --exclude 'PS4Recomp-src' --exclude '/data' --exclude '/data.copying' "$KIT/" "$OUT/stage/24mac/"
(cd "$OUT/stage" && zip -q -r -X -y "../$ZIP" 24mac)
rm -rf "${OUT:?}/stage"
if unzip -l "$OUT/$ZIP" | grep -qiE 'eboot\.app/|24mac/data/|CUSA37933|\.game-folder|setup\.log|\.private|signing/'; then
  echo "STOP: the zip contains game or personal files"; exit 1
fi
SHA=$(shasum -a 256 "$OUT/$ZIP" | cut -d' ' -f1)
# the engine fingerprint: 24mac.app skips the rebuild when it matches the engine that built the game
ENGINE=$(/usr/bin/python3 -I "$HERE/engine-id.py" "$KIT")
[[ "$ENGINE" =~ ^[0-9a-f]{64}$ ]] || { echo "STOP: engine fingerprint failed"; exit 1; }
SIZE=$(stat -f%z "$OUT/$ZIP")
# signed with the key that only lives on this Mac (signing/): 24mac.app refuses updates without it
SIG=$("$SIGN" sign "$KEY" "$VER" "$SHA")
"$SIGN" verify "$(cat "$HERE/signing/update-signing-key.public")" "$VER" "$SHA" "$SIG" >/dev/null || { echo "STOP: signature check failed"; exit 1; }
/usr/bin/python3 -I - "$OUT/latest.json" "$VER" "$NOTES" "$URL" "$SHA" "$SIZE" "$SIG" "$ENGINE" <<'PY'
import json, sys
out, ver, notes, url, sha, size, sig, engine = sys.argv[1:]
json.dump({"version": ver, "notes": notes, "url": url, "sha256": sha, "size": int(size), "signature": sig,
           "engine": engine},
          open(out, "w"), indent=2)
PY
echo "engine $ENGINE"
echo "made $OUT/$ZIP ($((SIZE / 1048576)) MB) and $OUT/latest.json"
echo "download URL inside latest.json: $URL"
[ -n "${RELEASE_BASE:-}" ] || echo "Upload both files to a new GitHub release with the tag v$NAME on $REPO (see GITHUB-RELEASE-STEPS.txt)."

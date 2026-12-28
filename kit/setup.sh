#!/bin/bash
# 24mac: NHL 24 (CUSA37933, version 1.60) on Apple Silicon with PS4Recomp. Setup.
# Recompiles YOUR copy of the game into eboot.app next to this script. Nothing is downloaded.
# Two ways to build, asked at the start (or chosen with an option):
#   --supplied  the ready-built engine in engine/ (default; needs only Apple's Command Line Tools)
#   --homebrew  builds PS4Recomp from source/ with your Homebrew tools (go cmake ninja freetype ffmpeg)
# Takes about 10 minutes the first time (Homebrew: a few more). The build files are kept in build/
# (about 8 GB), so running it again after an update usually takes about a minute. CLEAN_BUILD=1 deletes them.
#
# Usage: ./setup.sh [--supplied | --homebrew] [path to your CUSA37933 1.60 game folder]
#        (without a path it looks for a CUSA37933* folder next to this script)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"
EXPECT_VER=01.60
LOG="$HERE/setup.log"
: > "$LOG"
MODE=
while [ $# -gt 0 ]; do
  case "$1" in
    --supplied) MODE=supplied; shift ;;
    --homebrew) MODE=homebrew; shift ;;
    -h|--help) sed -n '2,12p' "$HERE/setup.sh"; exit 0 ;;
    *) break ;;
  esac
done

say()  { printf '\n==> %s\n' "$*"; }
fail() { printf '\nSETUP STOPPED: %s\n' "$*" >&2; exit 1; }

# APP_VER of a game folder, read from sce_sys/param.sfo
app_ver() {
  /usr/bin/python3 -I - "$1/sce_sys/param.sfo" 2>/dev/null <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
kt, dt, n = struct.unpack('<III', d[8:20])
for i in range(n):
    ko, fmt, ln, mx, do = struct.unpack('<HHIII', d[20 + 16*i:36 + 16*i])
    if d[kt + ko:d.index(b'\0', kt + ko)] == b'APP_VER':
        print(d[dt + do:dt + do + ln].rstrip(b'\0').decode())
PY
}

say "Checking this Mac"
[ "$(uname -m)" = arm64 ] || fail "this needs an Apple Silicon Mac (M1 or newer)."
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
  xcode-select --install >/dev/null 2>&1 || true
  fail "Apple's Command Line Tools are needed (the free compiler from Apple). An install window should have opened: click Install, wait for it to finish, then run ./setup.sh again. (No window? Run:  xcode-select --install)"
fi
SDK=$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo 0)
[ "${SDK%%.*}" -ge 26 ] 2>/dev/null || fail "Apple's Command Line Tools are too old (macOS SDK $SDK; 26 or newer is needed). Update macOS to 26 (Tahoe) or newer, then in System Settings > General > Software Update install the Command Line Tools update (or run: xcode-select --install)."
xattr -dr com.apple.quarantine "$HERE" 2>/dev/null || true
echo "ok: Apple Silicon, macOS $(sw_vers -productVersion), Command Line Tools (SDK $SDK)"

BREW=$(command -v brew || ls /opt/homebrew/bin/brew 2>/dev/null || true)
if [ -z "$MODE" ]; then
  if [ -n "$BREW" ] && [ -t 0 ]; then
    echo
    echo "How should 24mac build the game?"
    echo "  1) Supplied engine (recommended: uses the ready-built engine in this folder)"
    echo "  2) Homebrew (builds PS4Recomp from the included source with your Homebrew tools)"
    read -r -p "Choose 1 or 2 [1]: " ans
    case "$ans" in 2) MODE=homebrew ;; *) MODE=supplied ;; esac
  else
    MODE=supplied
  fi
fi

if [ "$MODE" = supplied ]; then
  [ -x engine/bin/ps4-recomp ] && [ -x engine/bin/ninja ] || fail "the engine folder is missing or incomplete: unzip 24mac again."
  TOOL="$HERE/engine/bin/ps4-recomp"
  # only Apple's tools and the bundled engine: Homebrew copies of FFmpeg/FreeType are never mixed in
  TOOL_PATH="$HERE/engine/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  echo "ok: using the supplied engine"
else
  say "Building PS4Recomp from source/ with Homebrew (a few minutes)"
  [ -n "$BREW" ] || fail "Homebrew is not installed (https://brew.sh). Or run ./setup.sh --supplied to use the supplied engine."
  eval "$("$BREW" shellenv)"
  missing=()
  for t in go cmake ninja; do command -v $t >/dev/null || missing+=($t); done
  for p in freetype ffmpeg; do brew list --versions $p >/dev/null 2>&1 || missing+=($p); done
  [ ${#missing[@]} -eq 0 ] || fail "missing Homebrew packages: ${missing[*]}. Run:  brew install go cmake ninja freetype ffmpeg   (or use ./setup.sh --supplied)"
  GOV=$(go env GOVERSION | sed 's/^go//')
  [ "$(printf '%s\n1.27.1\n' "$GOV" | sort -V | head -1)" = 1.27.1 ] || fail "Go $GOV is too old (1.27.1 or newer needed). Run:  brew upgrade go"
  SRC_TAR="$HERE/source/PS4Recomp-nhl24-source.tar.xz"
  [ -f "$SRC_TAR" ] || fail "source/PS4Recomp-nhl24-source.tar.xz is missing: unzip 24mac again."
  # (re)extract when the source in the kit is newer than the extracted copy
  if [ ! -f PS4Recomp-src/.extracted ] || [ "$SRC_TAR" -nt PS4Recomp-src/.extracted ]; then
    rm -rf "$HERE/PS4Recomp-src"
    tar -xJf "$SRC_TAR" -C "$HERE" || fail "could not unpack the PS4Recomp source."
    touch PS4Recomp-src/.extracted
  fi
  (cd PS4Recomp-src && ./scripts/build.sh) >>"$LOG" 2>&1 || fail "building PS4Recomp failed (last lines of setup.log:)$(echo; tail -15 "$LOG")"
  TOOL="$HERE/PS4Recomp-src/bin/ps4-recomp"
  TOOL_PATH="$PATH"
  echo "ok: PS4Recomp built with Homebrew"
fi

say "Finding your NHL 24 $EXPECT_VER game folder"
GAME="${1:-}"
if [ -z "$GAME" ]; then
  for d in "$HERE"/CUSA37933*/ "$HERE"/../CUSA37933*/; do
    [ -d "$d/sce_sys" ] || continue
    if [ "$(app_ver "$d")" = "$EXPECT_VER" ]; then GAME="$d"; break; fi
    echo "skipping $d (version $(app_ver "$d"), need $EXPECT_VER)"
  done
fi
[ -n "$GAME" ] || fail "no CUSA37933 folder of version $EXPECT_VER found. Put your game folder (the one with eboot.bin and sce_sys inside) into the 24mac folder, or run:  ./setup.sh /path/to/your/game/folder"
GAME="$(cd "$GAME" && pwd -P)"   # the real path: through a symlink the build would skip the game modules
[ -f "$GAME/eboot.bin" ] || fail "$GAME has no eboot.bin: use your extracted/decrypted game folder."
V=$(app_ver "$GAME")
[ "$V" = "$EXPECT_VER" ] || fail "$GAME is version ${V:-unknown}; this needs $EXPECT_VER (base game + 1.60 update merged)."
echo "ok: $GAME (version $V)"

pgrep -f 'MacOS/eboot$' >/dev/null && fail "the game is running: quit it first."
# build files from another game folder (or a build that was never finished) are not reused
if [ -d build ] && { [ ! -f .game-folder ] || [ "$(cat .game-folder)" != "$GAME" ]; }; then rm -rf build; fi
# a different engine starts from a clean build folder: old build files are never mixed with a new engine
TOOL_ID=$(shasum -a 256 "$TOOL" | cut -d' ' -f1)
if [ -d build ] && [ "$(cat build/.tool-id 2>/dev/null)" != "$TOOL_ID" ]; then rm -rf build; fi
if [ -d build ]; then
  say "Recompiling NHL 24 for this Mac (an update: usually about a minute, up to 10; your game files are only read)"
else
  say "Recompiling NHL 24 for this Mac (about 10 minutes; your game files are only read)"
fi
PATH="$TOOL_PATH" "$TOOL" build "$GAME" -o build >>"$LOG" 2>&1 \
  || fail "recompiling the game failed (last lines of setup.log:)$(echo; tail -15 "$LOG")"
echo "$TOOL_ID" > build/.tool-id
rm -rf eboot.app && cp -R build/eboot.app eboot.app
xattr -dr com.apple.quarantine eboot.app 2>/dev/null || true
# build/ (7-8 GB) is kept so that updates only rebuild what changed: CLEAN_BUILD=1 deletes it
[ "${CLEAN_BUILD:-0}" = 1 ] && rm -rf build
echo "$GAME" > .game-folder
echo "$MODE" > .engine-mode

say "Done. Start the game with 24mac.app (or double-click \"Play 24mac.command\", or ./play.sh)"

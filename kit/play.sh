#!/bin/zsh
# Play NHL 24 1.60 (PS4Recomp + the NHL 24 fixes). Logs go to logs/run-NAME.log next to this script.
# The game kills itself after 10 s without a new frame, so a GPU hang can't freeze the Mac.
# Usage: ./play.sh [NAME]
HERE=${0:A:h}
# The game version eboot.app was built from: the game data must be the same version (APP_VER in
# sce_sys/param.sfo), or the game crashes at startup. Change it only after rebuilding for another version.
EXPECT_VER=01.60
# APP_VER of a game folder (read from param.sfo)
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
# Game data: GAME_DIR if set, else the folder setup.sh built from (.game-folder), else the CUSA37933*
# folder of version EXPECT_VER inside this folder, else next to it. Folders of other versions are skipped.
[ -z "$GAME_DIR" ] && [ -f "$HERE/.game-folder" ] && GAME_DIR=$(<"$HERE/.game-folder")
if [ -z "$GAME_DIR" ]; then
  for d in "$HERE"/CUSA37933*(N/) "$HERE"/../CUSA37933*(N/); do
    [ -d "$d/sce_sys" ] || continue
    v=$(app_ver "$d")
    if [ "$v" = "$EXPECT_VER" ]; then GAME_DIR=${d:A}; break; fi
    echo "skipping ${d:A}: version ${v:-unknown}, this build needs $EXPECT_VER"
  done
fi
echo "game data: ${GAME_DIR:-not found}"
cd "$HERE" || exit 1
# Saves, settings and the game's own data (download0, temp0) live in data/ inside this folder, so
# everything is in one place and easy to back up. Updates leave data/ alone. PS4RECOMP_DATA_DIR=<dir>
# puts it elsewhere. The first launch copies NHL 24's saves, settings and download0 from the old
# location; the old copy is left where it was. temp0 is a cache the game rebuilds, so it isn't copied.
DATA_DIR=${PS4RECOMP_DATA_DIR:-$HERE/data}
OLD_DATA="$HOME/Library/Application Support/PS4Recomp"
if [ ! -d "$DATA_DIR" ]; then
  TMP="$DATA_DIR.copying"
  rm -rf "$TMP"
  mkdir -p "$TMP/saves" "$TMP/download0" "$TMP/settings" || exit 1
  for s in "$OLD_DATA"/saves/*"[CUSA37933]"(N/); do cp -Rp "$s" "$TMP/saves/" || exit 1; done
  if [ -d "$OLD_DATA/download0/CUSA37933" ]; then cp -Rp "$OLD_DATA/download0/CUSA37933" "$TMP/download0/" || exit 1; fi
  if [ -f "$OLD_DATA/settings/CUSA37933.cfg" ]; then cp -p "$OLD_DATA/settings/CUSA37933.cfg" "$TMP/settings/" || exit 1; fi
  mv "$TMP" "$DATA_DIR" || exit 1
  if [ -d "$OLD_DATA/saves" ]; then echo "copied NHL 24 saves and settings from $OLD_DATA to $DATA_DIR"; fi
fi
export PS4RECOMP_DATA_DIR=$DATA_DIR
echo "saves and settings: $DATA_DIR"
[ -d "$GAME_DIR/sce_sys" ] || { echo "no $EXPECT_VER game data found: run ./setup.sh first (or set GAME_DIR=...)"; exit 1; }
V=$(app_ver "$GAME_DIR")
[ "$V" = "$EXPECT_VER" ] || { echo "game data at $GAME_DIR is version ${V:-unknown}, this build needs $EXPECT_VER: not starting"; exit 1; }
if pgrep -f 'ps4-recomp build|scripts/build.sh' >/dev/null; then echo "a build is running"; exit 1; fi
[ -x ./eboot.app/Contents/MacOS/eboot ] || { echo "eboot.app is missing: run ./setup.sh first"; exit 1; }
if pgrep -f 'MacOS/eboot$' >/dev/null; then echo "a game is already running"; exit 1; fi
mkdir -p logs
NAME=${1:-play}
LOG=logs/run-$NAME.log
# Hang hunt: HANGHUNT=1 has command buffers report which GPU step faulted, and waits long enough
# (20 s) for macOS to report the GPU hang itself.
if [ -n "$HANGHUNT" ]; then
  export PS4_GNM_ENCODER_STATUS=1 PS4_GNM_GPU_TIMEOUT=${PS4_GNM_GPU_TIMEOUT:-20000}; FREEZE_S=${FREEZE_S:-25}
fi
# The ice fix is built into the runtime (FIX 22), off since fix 42 (PS4_NHL24_ICE_FIX=1 turns it on). Hand-edited shaders
# (debugging only): PS4_GNM_MSL_OVERRIDE=<dir>.
# Bug reports: F12 (or Cmd+P) in the game saves a screenshot in reports/shots-NAME and marks the log.
# 24mac's "Make Report Zip" packs them with the log; nothing is sent anywhere.
SHOTS=$HERE/reports/shots-$NAME
mkdir -p "$SHOTS"
PS4_APP_DIR="$GAME_DIR" PS4_DIRECT_MEM_SIZE=${PS4_DIRECT_MEM_SIZE:-8g} \
PS4_EQ_TRACE=1 PS4_INPUT_TRACE=1 PS4_STALL_WATCHDOG=5000 PS4_GNM_HANG_REPORT_MS=3000 \
PS4_REPORT_KEY=1 PS4_SCREENSHOT_DIR="$SHOTS" PS4_SCREENSHOT_EVERY=1000000000 \
  ./eboot.app/Contents/MacOS/eboot > $LOG 2>&1 &
P=$!
echo "game pid $P, log $LOG"
SAMPLED=; TICK=0
while kill -0 $P 2>/dev/null; do
  sleep 2
  # every 10 s: system memory state (is the Mac short of memory when it freezes?), in its own
  # file: the game's log is not opened for appending, so lines added to it get overwritten
  TICK=$((TICK+1))
  if [ $((TICK % 5)) -eq 0 ]; then
    echo "[play-mem] $(date +%T) free $(memory_pressure -Q 2>/dev/null | grep -oE '[0-9]+%') game RSS $(( $(ps -o rss= -p $P 2>/dev/null || echo 0) / 1024 )) MiB, $(sysctl -n vm.swapusage | sed 's/  */ /g'), compressed $(( $(vm_stat | awk '/occupied by compressor/{gsub(/\./,"",$NF); print $NF}') * 16 / 1024 )) MiB" >> logs/mem-$NAME.log
  fi
  # first sign of a GPU hang: snapshot every thread (shows a CPU-side deadlock if there is one)
  if [ -z "$SAMPLED" ] && tail -300 $LOG | grep -q "GPU hang report"; then
    SAMPLED=1; sample $P 3 -file logs/sample-$NAME.txt >/dev/null 2>&1 &
  fi
  if tail -200 $LOG | grep -qE "wait on queue [0-9]+ 'init' blocked ([0-9]+)\.[0-9] s" && \
     [ $(tail -200 $LOG | grep -oE "'init' blocked [0-9]+" | tail -1 | grep -oE '[0-9]+$') -ge ${FREEZE_S:-10} ] || \
     tail -200 $LOG | grep -qE "GPU watchdog: .*disabling GPU rendering|Ignored \(for causing prior"; then
    echo "[play] frozen for >${FREEZE_S:-10} s: killing the game" | tee -a $LOG
    kill $P; sleep 3; kill -9 $P 2>/dev/null
    break
  fi
done
rmdir "$SHOTS" 2>/dev/null # no report screenshots this run
echo "[play] game exited" | tee -a $LOG

#!/bin/sh
# Headless benchmark run of the game under VIctory.
#
#   bench.sh <label> [seconds]
#
# Starts from a fresh copy of base-data (a save that loads straight into the
# world), runs the game headless for <seconds> (default 300), then stops it
# and everything it started, and prints frame-time statistics of the gameplay
# part (analyze.py).
#
# Folders (BENCH_DIR, default $VICTORY_HOME/bench, VICTORY_HOME as in
# run-victory.sh):
#   base-data/   VIctory save data to start every run from (copy it from
#                $VICTORY_HOME/data after a save you want to measure)
#   cache/       VIctory's cache, kept between runs (shaders, pipelines)
#   prefix/      the Wine prefix of benchmark runs
#   runs/        one folder per run: log.txt, info.txt, summary.txt
#
# Needs weston (headless display), pulseaudio (a silent sound server: without
# sound the title stays on its loading screen) and python3.
#
# Environment passes through to run-victory.sh, e.g.:
#   VICTORY_GAME_DIR=...                   your game folder (required, as for the launcher)
#   VICTORY_EXE=.../victory-original.exe   another build
#   VICTORY_HOLE_CACHE=0                   any VIctory switch
#   VICTORY_KEYS=10:Enter,...              the scripted keys (default below)
#   BENCH_CAPTURE=1                        save frames as PNG (see below)
#   BENCH_CAPTURE_FRAMES=...               more frames to save, by number
#   BENCH_STEADY_S=60                      stop once streaming is done and this many
#                                          seconds of steady play followed (0: run all <seconds>)
#   BENCH_SHOTS="45 55 65"                 screenshots of the headless display at these
#                                          seconds after the start, into <run>/shots
#                                          (weston-screenshooter: a few ms each, so a
#                                          timed run of the release build checks the
#                                          picture too)
#   BENCH_PULSE_LIB=<folder>               a libpulse folder for LD_LIBRARY_PATH, if needed
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
VICTORY_HOME=${VICTORY_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/victory}
B=${BENCH_DIR:-$VICTORY_HOME/bench}
PY=${PYTHON:-python3}
LAUNCHER="$(dirname "$HERE")/run-victory.sh"
STEAM_ROOT=${STEAM_ROOT:-$HOME/.steam/steam}
PROTON_DIR=${PROTON_DIR:-$STEAM_ROOT/steamapps/common/Proton - Experimental}
export VICTORY_HOME STEAM_ROOT PROTON_DIR
label=${1:?usage: bench.sh <label> [seconds]}
secs=${2:-300}

if pgrep -f 'victory[^ /]*\.exe run' >/dev/null; then
    echo "bench: the game is already running; not starting" >&2
    exit 2
fi
[ -d "$B/base-data" ] || { echo "bench: no $B/base-data (a save to start from; see the top of this script)" >&2; exit 2; }
mkdir -p "$B/runs" "$B/work" "$B/cache" "$B/prefix"

run="$B/runs/$(date +%Y%m%d-%H%M%S)-$label"
mkdir -p "$run/captures"
rm -rf "$B/work/data"
cp -a "$B/base-data" "$B/work/data"
ln -sfn "$B/cache" "$B/work/cache"
ln -sfn "$B/prefix" "$B/work/prefix"

export VICTORY_BENCH_DIR="$B/work"
[ -n "${BENCH_SHOTS:-}" ] && export VICTORY_WESTON_DEBUG=1
export VICTORY_KEYS="${VICTORY_KEYS-10:Enter,12:Enter,14:Enter}"
# BENCH_CAPTURE=1: save frames as PNG (in-game: 2, 6, 30, 80, 200, 400 after the
# world's first frame; before it every 16th). Off for timed runs: it costs time.
if [ "${BENCH_CAPTURE:-0}" = 1 ]; then
    # shellcheck disable=SC1003 # '\\' is tr's backslash, not an escaped quote
    VICTORY_CAPTURE="Z:$(printf '%s' "$run/captures" | tr / '\\')"
    export VICTORY_CAPTURE
    export VICTORY_CAPTURE_WORLD=1 VICTORY_CAPTURE_WORLD_ALSO="${VICTORY_CAPTURE_WORLD_ALSO-15,50,120,200,300,400,550,700,900,1200,1600,2200,3000}"
fi
[ -n "${BENCH_CAPTURE_FRAMES:-}" ] && export VICTORY_CAPTURE_FRAMES="$BENCH_CAPTURE_FRAMES"
unset DISPLAY WAYLAND_DISPLAY
{
    echo "label=$label secs=$secs started=$(date -u +%FT%TZ)"
    echo "exe=${VICTORY_EXE:-default}"
    env | grep -E '^VICTORY_' | sort
} > "$run/info.txt"

# A private sound server with a silent output, so the run neither needs nor
# disturbs the desktop's own.
PULSE=${PULSEAUDIO:-pulseaudio}
mkdir -p "$run/pulse"
printf '%s\n' 'load-module module-null-sink sink_name=bench_null' 'set-default-sink bench_null' \
    "load-module module-native-protocol-unix auth-anonymous=1 socket=$run/pulse/sock" > "$run/pulse/default.pa"
HOME="$run/pulse" XDG_RUNTIME_DIR="$run/pulse" "$PULSE" -n -F "$run/pulse/default.pa" --daemonize=no \
    --exit-idle-time=-1 > "$run/pulse/log.txt" 2>&1 &
pulse_pid=$!
i=0
while [ ! -S "$run/pulse/sock" ] && [ "$i" -lt 50 ]; do sleep 0.2; i=$((i + 1)); done
[ -S "$run/pulse/sock" ] || { echo "bench: the sound server did not start" >&2; kill "$pulse_pid"; exit 3; }
export PULSE_SERVER="unix:$run/pulse/sock"
if [ -n "${BENCH_PULSE_LIB:-}" ]; then export VICTORY_EXTRA_LIBS="$BENCH_PULSE_LIB"; fi

setsid sh "$LAUNCHER" > "$run/log.txt" 2>&1 &
leader=$!
echo "bench: run $run (pid $leader), $secs s"
# RAM, CPU, VRAM and GPU use beside it (sample.sh, into usage.csv).
sh "$HERE/sample.sh" "$run" "$leader" &
# Screenshots (BENCH_SHOTS): weston started with --debug for weston-screenshooter.
if [ -n "${BENCH_SHOTS:-}" ]; then
    mkdir -p "$run/shots"
    (
        cd "$run/shots" || exit
        start=$(date +%s)
        for t in $BENCH_SHOTS; do
            while [ $(($(date +%s) - start)) -lt "$t" ]; do
                kill -0 "$leader" 2>/dev/null || exit
                sleep 1
            done
            XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} WAYLAND_DISPLAY=wayland-victory \
                weston-screenshooter > /dev/null 2>&1 && for f in wayland-screenshot-*.png; do
                    [ -f "$f" ] && mv "$f" "shot-$(printf %04d "$t").png"
                done
        done
    ) &
fi

waited=0
while [ "$waited" -lt "$secs" ] && kill -0 "$leader" 2>/dev/null; do
    sleep 5
    waited=$((waited + 5))
    # Streaming done and enough steady play after it (analyze.py): enough.
    if [ "${BENCH_STEADY_S:-60}" -gt 0 ] && [ $((waited % 10)) = 0 ] && [ "$waited" -ge 90 ]; then
        have=$("$PY" -I "$HERE/analyze.py" --steady-seconds "$run" 2>/dev/null || echo -1)
        if [ "${have:--1}" -ge "${BENCH_STEADY_S:-60}" ]; then
            echo "bench: streaming done, ${have}s of steady play; stopping after ${waited}s" | tee -a "$run/info.txt"
            break
        fi
    fi
done
kill -0 "$leader" 2>/dev/null || echo "bench: the game exited by itself after ~${waited}s" | tee -a "$run/info.txt"

# Stop: the game and its Wine processes, the headless display, the process group.
WINEPREFIX="$B/prefix/pfx" "$PROTON_DIR/files/bin/wineserver" -k 2>/dev/null
kill -TERM -- "-$leader" 2>/dev/null
sleep 3
kill -KILL -- "-$leader" 2>/dev/null
pkill -f 'socket=wayland-victory' 2>/dev/null
for p in $(pgrep -f 'victory[^ /]*\.exe run'); do kill -KILL "$p" 2>/dev/null; done
kill "$pulse_pid" 2>/dev/null
echo "stopped=$(date -u +%FT%TZ) after=${waited}s" >> "$run/info.txt"

"$PY" -I "$HERE/analyze.py" "$run" | tee "$run/summary.txt"

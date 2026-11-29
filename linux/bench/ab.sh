#!/bin/sh
# Back-to-back benchmark runs (bench.sh), then their summaries side by side.
#
#   ab.sh <seconds> <label>=<env assignments> [<label>=<env assignments> ...]
#
# e.g. ab.sh 360 old="VICTORY_EXE=$D/victory-original.exe" new=""
#      ab.sh 360 cache="" nocache="VICTORY_HOLE_CACHE=0"
#
# BENCH_DIR and VICTORY_HOME as in bench.sh.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
VICTORY_HOME=${VICTORY_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/victory}
B=${BENCH_DIR:-$VICTORY_HOME/bench}
PY=${PYTHON:-python3}
secs=${1:?usage: ab.sh <seconds> <label>=<env> ...}
shift
# Each run also takes screenshots (BENCH_SHOTS: through the opening cutscene,
# then gameplay) and stops after 30 s of steady play (BENCH_STEADY_S); with
# ImageMagick, a contact sheet per run lands in <run>/shots.jpg.
export BENCH_SHOTS="${BENCH_SHOTS-45 55 65 75 85 95 105 150 220}"
export BENCH_STEADY_S="${BENCH_STEADY_S-30}"
runs=""
for arm in "$@"; do
    label=${arm%%=*}
    assignments=${arm#*=}
    echo "== $label: $assignments"
    # shellcheck disable=SC2086
    env $assignments "$HERE/bench.sh" "$label" "$secs" > /dev/null 2>&1
    # shellcheck disable=SC2012 # run folders are named by date: the last in ls order is the newest
    run=$(ls -d "$B"/runs/*-"$label" | tail -1)
    runs="$runs $run"
    if command -v montage > /dev/null && ls "$run/shots"/shot-*.png > /dev/null 2>&1; then
        montage "$run/shots"/shot-*.png -tile 5x -geometry 384x216+2+2 "$run/shots.jpg" 2> /dev/null &&
            echo "   sheet: $run/shots.jpg"
    fi
    sleep 10
done
# shellcheck disable=SC2086
"$PY" -I "$HERE/analyze.py" $runs

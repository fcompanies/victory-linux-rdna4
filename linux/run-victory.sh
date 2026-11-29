#!/bin/sh
# Starts the game under VIctory through Proton, with the settings this fork is
# tuned and played with (README.md, "Setup and run").
#
# Add this script to Steam as a non-Steam game, or run it from a terminal.
# Every setting below can be overridden from the environment.
#
# --- Where your files are ---------------------------------------------------
#
#   VICTORY_GAME_DIR   your own game folder, the one that holds
#                      game_scarlett_master.exe (required)
#   STEAM_ROOT         your Steam installation (default: ~/.steam/steam)
#   PROTON_DIR         the Proton to run with
#                      (default: $STEAM_ROOT/steamapps/common/Proton - Experimental)
#   VICTORY_HOME       where the Wine prefix, VIctory's cache and save data,
#                      and victory-play.exe (from build-play.sh) are kept
#                      (default: ${XDG_DATA_HOME:-~/.local/share}/victory)
#   VICTORY_SRC        the VIctory source tree, used when victory-play.exe is
#                      missing (default: the folder above this script)
#   VICTORY_EXE        the victory.exe to start (default: $VICTORY_HOME/victory-play.exe,
#                      else $VICTORY_SRC/target/x86_64-pc-windows-msvc/release/victory.exe)
#   VICTORY_CONSOLE    the console profile (default: series-x; series-s is faster, softer)
#
# --- Optional ---------------------------------------------------------------
#
#   VICTORY_VKD3D         a folder with another vkd3d-proton's d3d12.dll and
#                         d3d12core.dll than Proton's (default: empty, Proton's)
#   VICTORY_WINESERVER=1  start a wineserver built with wineserver-views/views-tree.patch
#                         (default: 0); VICTORY_WINESERVER_DIR is its install folder
#                         (default: $VICTORY_HOME/wineserver-views, with bin/wineserver
#                         and built-for-proton-version in it)
#   VICTORY_EXTRA_LIBS    more library folders for LD_LIBRARY_PATH
#   VICTORY_BENCH_DIR     set by bench/bench.sh: a prefix, data and cache of its own
#   VICTORY_DRY_RUN=1     print the settings resolved below and exit before
#                         anything is started (no display, wineserver or Proton)
set -eu

# Steam injects its overlay through LD_PRELOAD and its runtime through
# LD_LIBRARY_PATH; neither is meant for this host-side script.
unset LD_PRELOAD LD_LIBRARY_PATH

HERE=$(cd "$(dirname "$0")" && pwd)
: "${VICTORY_GAME_DIR:?set VICTORY_GAME_DIR to your game folder (the one with game_scarlett_master.exe)}"
STEAM_ROOT=${STEAM_ROOT:-$HOME/.steam/steam}
PROTON_DIR=${PROTON_DIR:-$STEAM_ROOT/steamapps/common/Proton - Experimental}
VICTORY_HOME=${VICTORY_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/victory}
VICTORY_SRC=${VICTORY_SRC:-$(dirname "$HERE")}
PROTON="$PROTON_DIR/proton"
GAME="$VICTORY_GAME_DIR/game_scarlett_master.exe"

[ -f "$PROTON" ] || { echo "VIctory: no Proton at $PROTON (set PROTON_DIR or STEAM_ROOT)" >&2; exit 1; }
[ -f "$GAME" ] || { echo "VIctory: no $GAME (set VICTORY_GAME_DIR)" >&2; exit 1; }
mkdir -p "$VICTORY_HOME/prefix" "$VICTORY_HOME/cache" "$VICTORY_HOME/data"

# A Linux path as Wine sees it (drive Z: is the Linux root).
# shellcheck disable=SC1003 # '\\' is tr's backslash, not an escaped quote
winpath() { printf 'Z:%s' "$1" | tr / '\\'; }

# The play build (build-play.sh: release, no `diagnostics`, ~5-8 % faster than
# the diag build in the benchmark); the release build in the source tree if it
# is missing. VICTORY_EXE picks another (the diag build for the timeline
# profiler or frame captures).
VICTORY="$VICTORY_SRC/target/x86_64-pc-windows-msvc/release/victory.exe"
[ -f "$VICTORY_HOME/victory-play.exe" ] && VICTORY="$VICTORY_HOME/victory-play.exe"
VICTORY="${VICTORY_EXE:-$VICTORY}"
[ -f "$VICTORY" ] || { echo "VIctory: no $VICTORY; build it first (linux/build-play.sh)" >&2; exit 1; }

# --- This fork's tuned defaults ----------------------------------------------
# Lists written down on the title's threads and translated on ours, submissions
# joined in parts, uploads ahead (benchmark: steady 24 -> 30 fps, no 1-2 s
# freezes after loading). Each can be turned off from the environment:
# VICTORY_THIN=0, VICTORY_CARD_BUFFERS_MIN_KB= (empty).
export VICTORY_WINESERVER="${VICTORY_WINESERVER-0}"
VICTORY_VKD3D=${VICTORY_VKD3D-}
export VICTORY_THIN="${VICTORY_THIN-1}" VICTORY_JOIN_PARTS="${VICTORY_JOIN_PARTS-8}" VICTORY_UPLOAD_AHEAD="${VICTORY_UPLOAD_AHEAD-1}"
export VICTORY_CARD_BUFFERS_MIN_KB="${VICTORY_CARD_BUFFERS_MIN_KB-64}"
# The title's faulting stores done beside the guards: +2.8 % steady, but faces
# break (teeth through lips, a "zombie" mouth). Off; =1 turns it on.
export VICTORY_STORE_BESIDE="${VICTORY_STORE_BESIDE-0}"
# Textures stop at 80 % of the card (default 90), which leaves room for the
# desktop, the compositor and anything else sharing the card.
export VICTORY_TEXTURE_ROOM_PERCENT="${VICTORY_TEXTURE_ROOM_PERCENT-80}"
# 4 list-translating threads (default 8: with the title's 8 workers and our other
# pools that is more threads than most CPUs have) and 2 GB of windows of title
# memory in GPU-visible upload memory the CPU writes through the bus (GPU work
# 17.6 -> 15.5 ms a frame). Together about +3 % steady (30.2 vs 29.2 fps over 8
# runs), image run clean. VICTORY_THIN_THREADS=8 and VICTORY_WINDOWS_BAR_MB=0
# turn them off.
export VICTORY_THIN_THREADS="${VICTORY_THIN_THREADS-4}"
export VICTORY_WINDOWS_BAR_MB="${VICTORY_WINDOWS_BAR_MB-2048}"

# VICTORY_VKD3D=<folder with d3d12.dll and d3d12core.dll>: another vkd3d-proton
# than Proton's (which Proton copies into the prefix at every start). A copy of
# the executable is started from vkd3d-run/ beside that folder's DLLs: a
# program's own folder is searched before System32.
if [ -n "${VICTORY_VKD3D:-}" ]; then
    if [ -f "$VICTORY_VKD3D/d3d12.dll" ] && [ -f "$VICTORY_VKD3D/d3d12core.dll" ]; then
        RUN_DIR="$VICTORY_HOME/vkd3d-run"
        if mkdir -p "$RUN_DIR" \
            && cp -f "$VICTORY_VKD3D/d3d12.dll" "$VICTORY_VKD3D/d3d12core.dll" "$RUN_DIR/" \
            && cp -f "$VICTORY" "$RUN_DIR/victory.exe"; then
            if [ -f "${VICTORY%.exe}.pdb" ]; then cp -f "${VICTORY%.exe}.pdb" "$RUN_DIR/victory.pdb" || true; fi
            echo "VIctory: vkd3d-proton from $VICTORY_VKD3D (running $VICTORY as $RUN_DIR/victory.exe)" >&2
            VICTORY="$RUN_DIR/victory.exe"
        else
            echo "VIctory: could not set up $RUN_DIR; Proton's vkd3d-proton is used" >&2
        fi
    else
        echo "VIctory: no d3d12.dll and d3d12core.dll in VICTORY_VKD3D=$VICTORY_VKD3D; Proton's are used" >&2
    fi
fi

export STEAM_COMPAT_DATA_PATH="$VICTORY_HOME/prefix"
VICTORY_DATA="$VICTORY_HOME/data"
VICTORY_CACHE="$VICTORY_HOME/cache"
# Benchmark runs (bench/bench.sh): their own prefix, data and cache.
if [ -n "${VICTORY_BENCH_DIR:-}" ]; then
    export STEAM_COMPAT_DATA_PATH="$VICTORY_BENCH_DIR/prefix"
    VICTORY_DATA="$VICTORY_BENCH_DIR/data"
    VICTORY_CACHE="$VICTORY_BENCH_DIR/cache"
fi
mkdir -p "$STEAM_COMPAT_DATA_PATH"
VICTORY_DATA_DIR=$(winpath "$VICTORY_DATA")
VICTORY_CACHE_DIR=$(winpath "$VICTORY_CACHE")
VICTORY_GAME_DIR=$(winpath "$VICTORY_GAME_DIR")
export VICTORY_DATA_DIR VICTORY_CACHE_DIR VICTORY_GAME_DIR
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_ROOT"
# Microsoft d3dcompiler_47: Wine's built-in one cannot compile VIctory's helper
# shaders (isnan, RWByteAddressBuffer.InterlockedOr), which drops ExecuteIndirect.
export WINEDLLOVERRIDES="d3dcompiler_47=n${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
# VICTORY_EXTRA_LIBS: more library folders (e.g. libpulse for a headless benchmark).
if [ -n "${VICTORY_EXTRA_LIBS:-}" ]; then export LD_LIBRARY_PATH="$VICTORY_EXTRA_LIBS"; fi

# --- The settings this fork plays with (as upstream's scripts/play.ps1) ------
export VICTORY_TEXTURE_NO_WAIT=1 VICTORY_RELAY=2 VICTORY_WIDE_BACK=1 VICTORY_CARD_REHASH_RUNS=1
export VICTORY_JOIN_COPIES=1 VICTORY_INDIRECT_WINDOW=1 VICTORY_RELAY_COPY=1 VICTORY_CARD_STEPS=2
export VICTORY_INDIRECT_BATCH=2 VICTORY_MAP_THREADS="${VICTORY_MAP_THREADS-1}" VICTORY_TITLE_PRIORITIES=0 VICTORY_CARD_AWAKE=1
export VICTORY_SHOW_AFTER=1 VICTORY_AMBIENT=0.8 VICTORY_D3D12_DRED=light
export VICTORY_UNDER_WIDE="${VICTORY_UNDER_WIDE-0}" VICTORY_LAND_ECHO="${VICTORY_LAND_ECHO-0}"
# The title renders to this output size itself; the frame interval lets it go
# above 30 fps where it can (menus and videos reach 60; the game's clock stays right).
export VICTORY_OUTPUT="${VICTORY_OUTPUT-1920x1080}" VICTORY_FRAME_INTERVAL_MS="${VICTORY_FRAME_INTERVAL_MS-16.667}" VICTORY_KBM_GTA=1
# Scripted key presses through the start screens (frame:key, ...); empty for none.
export VICTORY_KEYS="${VICTORY_KEYS-10:Enter,12:Enter,14:Enter}"
export VICTORY_PLANES=0
# Frames waited their whole 500 ms pipeline budget (450-500 ms/frame) for pipelines
# no worker was making; draws without a pipeline are dropped either way.
export VICTORY_PIPELINE_WAIT_MS="${VICTORY_PIPELINE_WAIT_MS-0}"

# VICTORY_DRY_RUN=1: what would be started, and with what; nothing is.
if [ "${VICTORY_DRY_RUN:-0}" = 1 ]; then
    echo "proton=$PROTON"
    echo "victory=$VICTORY"
    echo "game=$GAME"
    echo "console=${VICTORY_CONSOLE:-series-x}"
    echo "prefix=$STEAM_COMPAT_DATA_PATH"
    env | grep -E '^(VICTORY_|WINEDLLOVERRIDES=)' | LC_ALL=C sort
    exit 0
fi

# No display (headless runs such as the benchmark): a headless weston with
# Xwayland for the length of the run. Needs weston installed.
if [ -z "${DISPLAY:-}" ] || [ ! -S "/tmp/.X11-unix/X${DISPLAY#:}" ]; then
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    export WAYLAND_DISPLAY=wayland-victory
    before=$(ls /tmp/.X11-unix 2>/dev/null || true)
    weston --backend=headless --renderer=gl --width=1920 --height=1080 \
        --socket="$WAYLAND_DISPLAY" --xwayland --idle-time=0 --no-config ${VICTORY_WESTON_DEBUG:+--debug} \
        > "${TMPDIR:-/tmp}/victory-weston.log" 2>&1 &
    WESTON_PID=$!
    trap 'kill "$WESTON_PID" 2>/dev/null || true' EXIT INT TERM
    i=0
    xsock=""
    while [ ! -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] || [ -z "$xsock" ]; do
        i=$((i + 1))
        if [ "$i" -ge 100 ] || ! kill -0 "$WESTON_PID" 2>/dev/null; then
            echo "Could not start the VIctory display; see ${TMPDIR:-/tmp}/victory-weston.log" >&2
            exit 1
        fi
        sleep 0.1
        for s in $(ls /tmp/.X11-unix 2>/dev/null || true); do
            # shellcheck disable=SC2086,SC2116 # unquoted on purpose: the echo joins the listing's lines with spaces
            case " $(echo $before) " in *" $s "*) ;; *) xsock=$s ;; esac
        done
    done
    export DISPLAY=":${xsock#X}"
fi

# VICTORY_WINESERVER=1: a wineserver that keeps mapped views in a tree
# (wineserver-views/README.txt), started for the prefix before Proton, which
# then uses it. Only while Proton is the version it was built for: another
# would refuse its protocol.
if [ "${VICTORY_WINESERVER:-0}" = 1 ]; then
    WS="${VICTORY_WINESERVER_DIR:-$VICTORY_HOME/wineserver-views}"
    if [ -x "$WS/bin/wineserver" ] && cmp -s "$WS/built-for-proton-version" "$PROTON_DIR/version"; then
        if WINEPREFIX="$STEAM_COMPAT_DATA_PATH/pfx" "$WS/bin/wineserver" -p30; then
            echo "VIctory: wineserver with views in a tree ($WS)" >&2
        else
            echo "VIctory: the wineserver in $WS did not start; Proton's own is used" >&2
        fi
    else
        echo "VIctory: no wineserver in $WS built for this Proton; Proton's own wineserver is used" >&2
    fi
fi

cd "$VICTORY_HOME"
exec python3 "$HERE/proton-direct.py" "$PROTON" run "$VICTORY" run "$GAME" --execute --console "${VICTORY_CONSOLE:-series-x}"

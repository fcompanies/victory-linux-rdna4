#!/bin/sh
# Builds the VIctory you play with: the release profile (thin LTO, one codegen
# unit) without the `diagnostics` feature, which costs ~5 % of the frame rate
# in the benchmark (23.3 against 22.1 fps steady), plus only the scripted keys
# (`victory-hle/keys`) that the launcher's VICTORY_KEYS and the benchmark use.
# Then copies it to $VICTORY_HOME/victory-play.exe, which run-victory.sh starts
# by default.
#
#   build-play.sh                     the release build for any x86-64 CPU
#   PLAY_CPU=native build-play.sh     for the building machine's CPU only (if it measured faster)
#   PLAY_INSTALL=0 build-play.sh      build without replacing victory-play.exe
#
# Needs: the pinned Rust toolchain with the x86_64-pc-windows-msvc target,
# lld-link and clang (LLVM) on PATH, and the MSVC CRT and Windows SDK
# libraries from xwin (`xwin --accept-license splat --output ~/.xwin`).
#
#   VICTORY_SRC    the VIctory source tree (default: the folder above this script)
#   VICTORY_HOME   where victory-play.exe is installed (default: ${XDG_DATA_HOME:-~/.local/share}/victory)
#   XWIN           the xwin output folder (default: ~/.xwin)
#
# The diagnostics build (timeline profiler, frame captures) is
# `cargo build --profile diag -p victory --features diagnostics` with the same
# environment; start it with
# VICTORY_EXE=$VICTORY_SRC/target/x86_64-pc-windows-msvc/diag/victory.exe.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
VICTORY_SRC=${VICTORY_SRC:-$(dirname "$HERE")}
VICTORY_HOME=${VICTORY_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/victory}
XWIN=${XWIN:-$HOME/.xwin}
cd "$VICTORY_SRC"
export CARGO_FEATURE_PURE=1
export CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_LINKER=lld-link
export CARGO_TARGET_DIR="$VICTORY_SRC/target-play${PLAY_CPU:+-$PLAY_CPU}"
export RUSTFLAGS="${PLAY_CPU:+-C target-cpu=$PLAY_CPU }-L native=$XWIN/crt/lib/x86_64 -L native=$XWIN/sdk/lib/um/x86_64 -L native=$XWIN/sdk/lib/ucrt/x86_64"
cargo build --locked --target x86_64-pc-windows-msvc --profile release -p victory --features victory-hle/keys
OUT="$CARGO_TARGET_DIR/x86_64-pc-windows-msvc/release"
# PLAY_INSTALL=0: build only (test it with VICTORY_EXE=$OUT/victory.exe first).
if [ "${PLAY_INSTALL:-1}" = 0 ]; then
    echo "built $OUT/victory.exe (not installed)"
    exit 0
fi
mkdir -p "$VICTORY_HOME"
[ -f "$VICTORY_HOME/victory-play.exe" ] && cp "$VICTORY_HOME/victory-play.exe" "$VICTORY_HOME/victory-play.exe.previous"
cp "$OUT/victory.exe" "$VICTORY_HOME/victory-play.exe"
cp "$OUT/victory.pdb" "$VICTORY_HOME/victory-play.pdb" 2>/dev/null || true
echo "victory-play.exe updated from $OUT"

# VIctory for Linux / Proton on AMD RDNA 4

A fork of [VIctory](https://github.com/Marvisak/VIctory), the GPL-3.0
compatibility layer that runs the Xbox Series build of GTA VI
(`game_scarlett_master.exe`, version 1.0.2.1) natively, from files you supply.

This fork is specialized for **Linux through Proton on AMD RDNA 4 GPUs
(Radeon RX 9000 series)** with Mesa RADV, and is tuned for the frame rate of
steady play.

> **No game files are included.** This repository contains no game code,
> assets, executables or data, and none is ever downloaded by it. You need
> your own, legally obtained copy of the game. This project is not affiliated
> with, endorsed by or connected to the game's developer or publisher.

## Requirements

- Linux (x86-64), a CPU with AVX2.
- Steam with **Proton Experimental** installed (Proton is used directly by the
  launcher; Steam does not have to run the game itself).
- An **AMD RDNA 4 GPU** (RX 9000 series) with a recent **Mesa RADV** driver.
  Other cards may work but are untested with this fork.
- Your own dump of the game (the folder holding `game_scarlett_master.exe`).
- `python3` (to start Proton's script) and, for headless benchmark runs only,
  `weston` and `pulseaudio`.
- To build: the Rust toolchain pinned in `rust-toolchain.toml` with the
  `x86_64-pc-windows-msvc` target, LLVM's `lld-link` and `clang`, and
  [`xwin`](https://github.com/Jake-Shadle/xwin) for the MSVC CRT and Windows SDK
  libraries.

## Build

VIctory is a Windows program, so it is cross-compiled for
`x86_64-pc-windows-msvc` and run through Proton.

```sh
rustup target add x86_64-pc-windows-msvc
cargo install xwin
xwin --accept-license splat --output ~/.xwin
export XWIN=~/.xwin

CARGO_FEATURE_PURE=1 CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_LINKER=lld-link \
RUSTFLAGS="-L native=$XWIN/crt/lib/x86_64 -L native=$XWIN/sdk/lib/um/x86_64 -L native=$XWIN/sdk/lib/ucrt/x86_64" \
cargo build --locked --release --target x86_64-pc-windows-msvc -p victory
```

The result is `target/x86_64-pc-windows-msvc/release/victory.exe`.

- **Play build:** `linux/build-play.sh` does the same (release profile, no
  `diagnostics`, plus the scripted keys the launcher uses) and installs it as
  `$VICTORY_HOME/victory-play.exe`, which the launcher starts by default.
  `PLAY_CPU=native linux/build-play.sh` builds for the building machine's CPU only.
- **Debug build:** add `--profile diag --features diagnostics` (timeline
  profiler, frame captures, more logging; about 5 % slower). Start it with
  `VICTORY_EXE=target/x86_64-pc-windows-msvc/diag/victory.exe`.

## Setup and run

1. Build (above).
2. Point the launcher at your game folder and Proton, and run it:

   ```sh
   VICTORY_GAME_DIR=/path/to/your/game_scarlett_master \
   PROTON_DIR="$HOME/.steam/steam/steamapps/common/Proton - Experimental" \
   linux/run-victory.sh
   ```

3. To start it from Steam, add `linux/run-victory.sh` as a non-Steam game and
   put the variables in its launch options, e.g.
   `VICTORY_GAME_DIR=/path/to/your/game_scarlett_master %command%`.
   Do not force a Proton version on the shortcut: the script calls Proton itself.

The first run translates shaders and builds pipelines, so it stutters; later
runs use the cache in `$VICTORY_HOME/cache`.

### Launcher variables

| Variable | Default | Meaning |
|---|---|---|
| `VICTORY_GAME_DIR` | (required) | Your game folder, the one holding `game_scarlett_master.exe` |
| `STEAM_ROOT` | `~/.steam/steam` | Your Steam installation |
| `PROTON_DIR` | `$STEAM_ROOT/steamapps/common/Proton - Experimental` | The Proton to run with |
| `VICTORY_HOME` | `${XDG_DATA_HOME:-~/.local/share}/victory` | Wine prefix, VIctory cache and save data, `victory-play.exe` |
| `VICTORY_SRC` | the folder above `linux/` | Source tree (for the fallback `target/.../release/victory.exe`) |
| `VICTORY_EXE` | `$VICTORY_HOME/victory-play.exe` | Another `victory.exe` to start |
| `VICTORY_CONSOLE` | `series-x` | `series-s`: 1080p profile, faster, softer picture |
| `VICTORY_VKD3D` | empty (Proton's) | A folder with another vkd3d-proton's `d3d12.dll` and `d3d12core.dll` |
| `VICTORY_WINESERVER` | `0` | `1`: start the patched wineserver (below) from `VICTORY_WINESERVER_DIR` |
| `VICTORY_OUTPUT` | `1920x1080` | The size the title renders its output at |
| `VICTORY_FRAME_INTERVAL_MS` | `16.667` | Lets the title go above 30 fps where it can |
| `VICTORY_KEYS` | `10:Enter,12:Enter,14:Enter` | Scripted key presses through the start screens; empty for none |
| `VICTORY_EXTRA_LIBS` | empty | More library folders for `LD_LIBRARY_PATH` |

Every other `VICTORY_...` switch is described in a comment where it is read in
the source, and in [docs/upstream-fork-readme.md](docs/upstream-fork-readme.md)
and [docs/README-fxceless.md](docs/README-fxceless.md).

## What this fork changes

### Tuned launcher defaults

Set in `linux/run-victory.sh`, each overridable from the environment:

- `VICTORY_THIN_THREADS=4`: four list-translation threads instead of eight
  (with the title's own eight workers and the layer's other pools, eight is
  more threads than most CPUs have).
- `VICTORY_WINDOWS_BAR_MB=2048`: 2 GB of windows of game memory kept in
  GPU-visible upload memory that the CPU writes through the bus. GPU work went
  from 17.6 to 15.5 ms a frame; together with the thread count about **+3 %
  steady fps** (30.2 vs 29.2 over 8 benchmark runs).
- `VICTORY_TEXTURE_ROOM_PERCENT=80`: textures stop at 80 % of video memory
  (default 90), leaving room for the desktop and anything else on the card.
- `VICTORY_STORE_BESIDE=0`: off, because although it gave +2.8 % it broke
  faces (teeth through lips).
- `VICTORY_THIN=1`, `VICTORY_JOIN_PARTS=8`, `VICTORY_UPLOAD_AHEAD=1`,
  `VICTORY_CARD_BUFFERS_MIN_KB=64`, `VICTORY_PIPELINE_WAIT_MS=0`,
  `VICTORY_FRAME_INTERVAL_MS=16.667` and the rest of upstream's play settings.

### AMD fixes

- 64-bit integer compares (`v_cmp_*_i64/u64`) are done on their two dwords
  (fxceless/victory-fork #1506, a backport of Marvisak/VIctory#1599): AMD's
  shader compiler answered ordered 64-bit compares wrongly when the two
  operands shared a register.
- The carry of `v_mad_u64_u32` is compared on dwords the same way
  (fxceless/victory-fork #1507), for the same AMD compiler behaviour.

### Engine detail switches (opt-in, from upstream PR #3817)

| Switch | What it does |
|---|---|
| `VICTORY_LOD_SCALE` | Level-of-detail distance scale (`0.05`-`1.0`; stock Series S 0.50, Series X 0.75) |
| `VICTORY_SMALL_CULL` | Culls small distant objects more (`0.25`-`16.0`, or `med`/`high`/`max`) |
| `VICTORY_VEHICLE_LOD_BIAS` | Vehicle level-of-detail bias (`-2.0`-`4.0`) |
| `VICTORY_LOW_SHADOWS` | Lower shadow map resolution (`1`/`low` = 1280 px) |
| `VICTORY_LOW_VOLUMETRIC` | Lower volumetric resolution. **Known to break indoor lighting.** |

### Experimental switches (opt-in)

| Switch | Status |
|---|---|
| `VICTORY_NATIVE_PIPELINES=1` | Runs the title's native GPU programs. Incomplete: renders black frames |
| `VICTORY_CARD_TOUCHED=1` | Looks only at buffer copies noted as touched (neutral in the benchmark) |
| `VICTORY_PEEK_QUICK=1` | Remembers answers about title memory (neutral in the benchmark) |
| `VICTORY_PIPELINE_DUMP=1` | Writes out pipeline descriptions for study |

### Wineserver views-tree patch (optional)

`linux/wineserver-views/views-tree.patch` keeps a process's mapped views in a
tree instead of a list in wineserver, which the title (with tens of thousands
of mapped views) otherwise spends a lot of time walking. Build Valve's wine
for your exact Proton version with it, then run with `VICTORY_WINESERVER=1`;
see [linux/wineserver-views/README.txt](linux/wineserver-views/README.txt).
No binaries are shipped.

### Benchmark tools

`linux/bench/bench.sh <label> [seconds]` runs the game headless from a fixed
save and prints frame-time statistics (`analyze.py`); `linux/bench/ab.sh`
runs several configurations back to back and compares them. See the comments
at the top of each script.

## Known issues

- Steady play is about **30 fps**.
- Textures stream in late: character skin can look black for several seconds
  until its textures load.
- Some flicker (trees, signs and far objects in places).
- Ray tracing is off.

## Credits

This is a tree of other people's work with more on top.

- **[Marvisak/VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and its
  contributors: the loader, the runtime services, the Direct3D 12 back end and
  the shader recompiler.
- **[fxceless/victory-fork](https://github.com/fxceless/victory-fork)**: the fork
  this tree grew from, and the people whose pull requests it carries; its PRs
  #1506 and #1507, the AMD 64-bit fixes, backporting Marvisak/VIctory#1599 by
  alexdeliu.
- **Upstream PR #3817 by lucaseddd**: the engine detail switches, from
  [ToLIManl/VIctory-Hydra](https://github.com/ToLIManl/VIctory-Hydra), with
  concepts from [HSgod/ps5-fpsunlocker-gta6](https://github.com/HSgod/ps5-fpsunlocker-gta6).
- **[DexNom/VIctory](https://github.com/DexNom/VIctory)**: ray tracing fixes,
  cube gradients, sparse textures, the FSR title profile and PC FidelityFX bridge.
- **[Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)**:
  the ambient light idea, pipeline workers, and work by romainhedouin.
- **[FQY55kai/ZJOU-VICTORY](https://github.com/FQY55kai/ZJOU-VICTORY)**.
- **[myokex/victory-amd](https://github.com/myokex/victory-amd)**: the guard over
  every view of a page (with Spexivus, joroyt and tightfall), and Joshua Odom's
  reads into title memory.
- **Geckomacabre** and **cxy0072019-sketch**: the texture read-back.
- The RX 7900 XTX fork whose README is kept in
  [docs/upstream-fork-readme.md](docs/upstream-fork-readme.md).
- **[XCL](https://github.com/ivall/xcl)** (GPL-2.0-only) was read for how the same
  title behaves under another layer; no code of it is here.
- **Wine bug [60868](https://bugs.winehq.org/show_bug.cgi?id=60868)** and
  **CachyOS/wine-cachyos#50** (ajsem, based on a version by neonbyte1): the
  wineserver views rb-tree patch.
- **[Valve Proton](https://github.com/ValveSoftware/Proton)**,
  **[vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton)** and
  **[Mesa RADV](https://www.mesa3d.org/)**, which make all of this run on Linux.
- This fork's changes were made with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later, as VIctory. See [LICENSE](LICENSE); the one file that is not
covered is named in [docs/asset-policy.md](docs/asset-policy.md).

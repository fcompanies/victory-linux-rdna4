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

## Current performance

**About 30 fps in steady play, about 26 fps while the world streams in**, on
the hardware below, with the defaults; **about 36.7 fps** in steady play with
the opt-in `VICTORY_WC_NO_BACK=1 VICTORY_WC_NO_BACK_MIN_KB=1024` (being
play-tested before it becomes a default, see below). That is real frames: no
frame generation, no upscaling tricks beyond what the game itself does.

Cutscene faces are now drawn right: the frozen and torn faces (mouths agape,
teeth under the nose, glowing eyes) are fixed by two changes ported from the
MJ26 fork (`VICTORY_TABLE_SLOT_WORDS` and `VICTORY_RAW_TYPED_LOADS`, both on
under Wine).

| | |
|---|---|
| GPU | AMD Radeon RX 9070 XT, 16 GB (RDNA 4, RADV GFX1201) |
| CPU | AMD Ryzen 7 9800X3D (8 cores / 16 threads) |
| OS / driver | Linux, Mesa RADV 26.2 |
| Runtime | Proton Experimental, vkd3d-proton (a recent CI build) |
| Game | Xbox Series build 1.0.2.1, Series X profile, 1920x1080 output |

### Benchmark

`linux/bench/bench.sh` plays from a fixed save, headless: the opening
cutscene, then the world streaming in, then steady play. Two back-to-back runs
of the current defaults:

| | Run 1 | Run 2 |
|---|---|---|
| Steady play | 30.6 fps | 30.2 fps |
| Steady frame time (median) | 32.7 ms | 33.0 ms |
| Worst frame, steady window | 34 ms | 34 ms |
| While the world streams in (first 110 s) | 26.5 fps | 25.7 fps |

### Resource use

Recorded by the benchmark every 2 s (`linux/bench/sample.sh`), median over
steady play of one run of the current defaults:

| | |
|---|---|
| Game RAM (resident) | 12.5 GB |
| System RAM in use (whole machine) | 21.7 of 31 GB |
| VRAM | 12.3 of 16 GB |
| GTT (system memory mapped for the GPU) | 5.1 GB |
| CPU | 10.2 cores busy of 16 threads (162 threads in the game process) |
| GPU busy (amdgpu `gpu_busy_percent`) | 100 %, at about 3.34 GHz |

So plan on **at least 16 GB of VRAM and 32 GB of RAM**, and a CPU with 8 fast
cores.

### Where the time goes

- **The GPU is busy, but its drawing is not the limit.** The driver reports it
  100 % busy (that counter includes copies and waits on any queue), while the
  layer's GPU timestamps measure about 15.5 ms of rendering in each ~33 ms frame.
- **The CPU side is.** The layer copies the game's memory to the GPU and back
  every frame: about 75 MB up and 30 MB of shader results merged back. The
  game's own threads also fault on guarded memory a few hundred times a frame,
  and each fault costs tens of microseconds under Wine.
- The 33 ms is real work, not a cap: removing the game's own 30 fps limiter
  and presenting without vsync both leave it at 30 fps (30.2 and 30.6).

### How it got here

| Stage | Steady fps |
|---|---|
| Starting point (upstream defaults under Proton) | ~18 |
| Release build without diagnostics | ~24 |
| Wine-specific fixes (memory queries, write-watch, hole questions) | ~27 |
| Patched wineserver, vkd3d-proton CI build, list threading, card buffers | ~29 |
| 4 list threads + 2 GB of write-through GPU memory (current defaults) | ~30.4 |
| No write-back of write-combined memory, copies of 1 MB+ (`VICTORY_WC_NO_BACK=1`, opt-in, being play-tested) | ~36.7 |
| Faulting stores done beside the guards (`VICTORY_STORE_BESIDE=1`, opt-in, being play-tested) | ~37.5 |

The face fix costs nothing measurable: 30.27/30.45 fps against 30.57/30.49
without it, same RAM, VRAM and CPU. `VICTORY_WC_NO_BACK` measured 36.97 and
36.35 fps against 30.38 and 30.28 off, with a clean image run.

Things that were measured and **not** kept (each at least two runs a side):
more or fewer landing threads, longer guard rests (worse: 28 and 25 fps),
fetching shader results on a separate copy queue, upstream's scalar-join fix
(#3593), and `VICTORY_WC_BAR=1` on top of `VICTORY_WC_NO_BACK` (38.4 and 38.7
fps, but most cutscene frames came out black). `VICTORY_STORE_BESIDE=1` had
been turned down for breaking faces; with the face fix it measures 37.70 and
37.41 fps against 37.04 and 36.60, with the faces right.

Picture fixes from the MJ26 fork with no measurable cost (37.6 fps either
way): bake draws of threaded lists translated in order (`VICTORY_THIN_BAKE`,
2 by default; it kept blocks of coloured noise out of clothes), and the
decoration bake's 51 programs known by name (a list of four hashes missed
the one cutscene faces are baked with).

The benchmark takes screenshots with the release build while it measures
(`BENCH_SHOTS`), so every timed run is also checked by eye.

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

- **Faces in cutscenes are distorted** (stretched nose and jaw, some faces
  black). It shows in every benchmark run, including builds from before this
  fork's changes. Ruled out so far: the memory-copy settings, the AMD float
  shortcuts, the 64-lane wave handling, the blend-shape compute passes and
  stale texture copies. The faces are posed in the skinning mesh shaders
  (`MSR_VS_TransformSkin`), which is where the search continues.
- Textures stream in late: character skin can look black for several seconds
  until its textures load.
- Steady play is about 30 fps (see above); 60 needs frames under 16.7 ms of work.
- Ray tracing is off.

## Resources consulted

- The [Marvisak/VIctory](https://github.com/Marvisak/VIctory) issue tracker and
  pull requests (also readable through its public mirror at
  [git.gtahub.st](https://git.gtahub.st/github/Marvisak--VIctory)), for fixes to
  port and reports from other GPUs. Ported: #3817 (engine detail switches) and
  fxceless #1506/#1507 (AMD 64-bit fixes). Tested and not kept: #3593.
- [AMD RDNA 2 Instruction Set Architecture](https://www.amd.com/content/dam/amd/en/documents/radeon-tech-docs/instruction-set-architectures/rdna2-shader-instruction-set-architecture.pdf)
  reference guide, for the console's GPU instructions.
- [DirectX Shader Compiler DXIL reference](https://github.com/microsoft/DirectXShaderCompiler/blob/main/docs/DXIL.rst)
  and the Direct3D 12 documentation, for what the translated shaders become.
- [vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton) and
  [Mesa RADV](https://docs.mesa3d.org/drivers/radv.html) documentation, for how
  D3D12 queues, heaps and memory types map onto the Linux driver.
- The [MJ26 fork](https://github.com/MJ26gaming/victory-rdna4-linux-rt-MJ26)
  (RX 9070 XT, Linux): ported its BC7 rotation fix (fxceless), the face
  network fixes (Beqren: table slot words, raw typed loads) and the
  write-combined memory switches.
- [Wine bug 60868](https://bugs.winehq.org/show_bug.cgi?id=60868) and
  CachyOS/wine-cachyos#50, for the wineserver views patch.
- The benchmark logs, the layer's timeline profiler (`VICTORY_TIMELINE`, debug
  build) and `perf`, for every number in this README.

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

# VIctory on a low-end laptop: the build, what works, what doesn't, and how to test

Notes, scripts and measured results from two days of tuning **VIctory** (the open-source layer that runs the Xbox
Series build of the title on Windows) on a weak gaming laptop, so that others with small cards don't have to repeat it.

**No game files, dumps, SDK material or anything for getting around DRM are in this repository, and none will be.**
You need your own copy of the game. Nothing here comes from the leaked Xbox GDK.

- **This repository is the complete build**: the source code of the layer measured here (Dathinel/victory-4gb, the
  fxceless/victory-fork line of [Marvisak's VIctory](https://github.com/Marvisak/VIctory), plus the ports listed in
  [laptop/docs/TRIED.md](laptop/docs/TRIED.md); `git log 52ac4ec0..HEAD` shows what was added here, each ported commit with its
  author), and the guide, results and scripts in [`laptop/`](laptop). GPL, as VIctory. The base's own README is kept at
  [docs/README-victory-4gb.md](docs/README-victory-4gb.md).
- Every measured run: [results/runs.md](laptop/results/runs.md).
- Settings for your card and RAM: [docs/SETTINGS-BY-VRAM.md](laptop/docs/SETTINGS-BY-VRAM.md).
- What still needs testing, and how: [docs/TESTING.md](laptop/docs/TESTING.md).

## The machine
RTX 3050 Laptop **4 GB** (Direct3D 12 budget ~3.37 GB), Intel i5-12450H (4 performance + 4 efficient cores), **16 GB RAM**,
Windows 11, Series S profile, 1280x720 output with the world drawn at half size (640x360) and the game's own upscaler.

## Result
| | gameplay | cutscenes | notes |
|---|---|---|---|
| Start (older G-line build) | ~2.8-3.1 fps | ~1-2 fps | textures missing, milky picture |
| Dathinel base + overnight greedy test ("BEAST") | 6.2 fps | 3.8 fps | |
| **Now (`-Fast`, build `laptop-fast`)** | **6.4 fps** (156 ms a frame) | **3.9 fps** | rooms lit and textured, no texture blinking, less haze |

What moved the needle, in order (each measured against a control run on the same day, 12-minute runs):
1. **The Dathinel/fxceless base** instead of the older line: about 2x.
2. **`VICTORY_TEXTURE_DROP_MIPS=2`** (soldsawn / fxceless #610): textures without their two largest levels fit on a 4 GB card;
   rooms load lit and textured instead of black, same fps.
3. **Texture keep** (quietdom, `VICTORY_TEXTURE_KEEP_MS`, 2 s): a texture the game streams out for a moment keeps its copy;
   4.3 -> 5.5 fps, the multi-second freezes and the blinking textures gone.
4. **Volumetrics left out** (`6f225b641c5b0708`, `5dc3b25986622949` in `VICTORY_SKIP_PIPELINES`): 5.5 -> 6.25 fps, no haze, no dark water blocks.
5. **`VICTORY_WIDE_MERGE=1`** (fxceless #1066): copy-back 33 -> 27 ms, cutscene copies 101 -> 56 ms, 6.42 fps.
6. `VICTORY_AMBIENT=1.2`, `VICTORY_AMBIENT_AIR=1.0`: the stand-in light without the milky look.
7. **Windows: hardware-accelerated GPU scheduling OFF.** On this laptop (RTX through the Intel display) turning it on cost ~20 %
   (6.4 -> 5.0 fps). Game Mode on and "High performance" GPU for `victory.exe` are fine.

## LowVRAM on the RTX 3050 Laptop 4 GB

`-Fast -LowVRAM` uses 960×540 output, 0.5 render scale, mip drop 4 and a 1,280 MiB texture budget. Add `-Release` to use the optimized executable and its own shader cache.

| 481-second run | Late gameplay | Steady median | DXGI local | Process dedicated | Process shared |
|---|---:|---:|---:|---:|---:|
| `-Fast -Lowest` | 6.23 FPS | 159.1 ms | 3,936 MiB | — | — |
| `-Fast -LowVRAM` | 6.24 FPS | 158.1 ms | 3,863 MiB | 3,882 MiB | 4,713 MiB |
| `-Fast -LowVRAM -Release` | 6.40 FPS | 157.4 ms | — | 3,838 MiB | 4,160 MiB |

The matched diagnostic screenshots kept the window mesh, props and lighting, with softer posters. Release used 553 MiB less shared GPU memory in the late samples, with a small frame-time improvement. The Release run had no matching capture or detailed stall trace. Each setting had one run in an indoor scene. See the [benchmark details](laptop/results/runs.md#lowvram-and-release) and [reproduction steps](laptop/docs/TESTING.md#reproduce-the-lowvram-comparison).

## Where the time goes (one 156 ms frame)
- CPU preparing ~55 ms: copying the game's changed memory to the card (~30 ms for ~80 MB; the Xbox has one shared memory, a PC does not),
  ~4,500 checks a frame of memory that did not change (~16 ms), translating 2,600-6,000 draws.
- Graphics card ~65-70 ms on the frame line (busy ~150 ms), spread over ~930 shaders, the largest 4 ms.
- Copy-back ~27 ms: what the card wrote that the game reads on the CPU.
- These run **one after another**: the game waits for each step. That, not resolution, is the ceiling: cutting the pixels by 44 %
  gained 4 %. Realistic on this hardware: ~8-10 fps; builds that show 14-30 fps run on 12 GB cards with 32-64 GB RAM.
- Cutscene "1 fps": at scene cuts the game loads a new set at once and 2+ GB is copied to the card in one frame
  (one measured frame: 6.9 s, 2.3 GB, 1.4 million page faults, card idle). Not solved yet.

## Using it
1. Build in an x64 MSVC developer shell with the Rust version in `rust-toolchain.toml`.

   ```powershell
   cargo build --locked --profile diag -p victory --features diagnostics --target-dir C:\vi\victory-build-dath9
   cargo build --locked --release -p victory --target-dir C:\vi\victory-build-dath9
   ```

   Build only the profiles you plan to use. The [GitHub release](https://github.com/real69xaros/victory-lowend-guide/releases/latest) also provides the Windows x64 Release executable. Extract it into the `release` subdirectory of your chosen `-FastBuildDir`.
2. Pre-build the shader cache with the same settings used for play. Run this from the repository root and choose the `diag` or `release` executable and cache directory for your preset.

   ```powershell
   $env:VICTORY_NAN_SCRUB = '1'
   $env:VICTORY_WAVE_WIDE_ONLY = '369cbe906ea72764,2cc4c197ee29e291,6f225b641c5b0708,2da4beb386509b77,02384a60fda6f2d0'
   $env:VICTORY_CACHE_DIR = 'C:\vi\victory-cache-dath-release'
   & 'C:\vi\victory-build-dath9\release\victory.exe' translate 'D:\Games\xbox-dump\path\to\shaders.rpf' --pipelines --jobs 10
   ```

   Use `C:\vi\victory-cache-dath2` for the diagnostic profiles. The first pre-build took about 35–40 minutes on this laptop.
3. Start the desired preset from the repository root.

   ```powershell
   .\laptop\scripts\play-victory.ps1 -Fast -LowVRAM -Release -Game 'D:\Games\xbox-dump\game_scarlett_master.exe'
   ```

   Use `-Fast` alone for the 720p diagnostic preset or `-Fast -LowVRAM` for diagnostic captures. The launcher accepts custom paths through `-FastBuildDir`, `-DiagCache`, `-ReleaseCache`, `-SaveSource`, `-FastData`, `-RunsDir` and `-WorkDir`. It copies an existing save directory from `-SaveSource` on first use. For a fresh start, leave that source absent. Both Fast profiles use the same Fast save directory.

## Share a performance or error report

From the repository root, run:

~~~powershell
.\laptop\scripts\play-victory.ps1 -Report -Symptom "Textures flicker in the prison room"
~~~

Attach the resulting JSON file in chat or to a bug report. It includes hardware, recent frame timings, the Windows GPU memory budget, warning counts and the longest logged stalls. For an older run, use the [session report script](laptop/scripts/new-session-report.ps1) with the path to that run's folder via `-RunDir`. Review any identifying details in the symptom you enter before sharing.

## Files
- `laptop/scripts/play-victory.ps1`: the launcher; `-Fast` is the measured setup.
- `laptop/scripts/victory-test.ps1`: one timed run with scripted keys and GPU-memory sampling. Diagnostics also supports frame captures.
- `laptop/scripts/run-tests.ps1`: several runs in a row, each with its own switches and build.
- `laptop/scripts/move.ps1`: a walking test (W held for ~5 minutes with turns).
- `laptop/scripts/report.sh`: `bash report.sh RUN1 RUN2`: fps, frame parts, cutscenes, texture queue, card memory, RAM, warnings.
- `laptop/scripts/beast-env.txt`: the switch set the tests start from.

Written with Claude Code (Claude Opus 5.5); every number comes from a real run on the laptop above.

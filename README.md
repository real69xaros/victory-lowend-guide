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
1. Build this repository (Rust per `rust-toolchain.toml`, MSVC):
   `cargo build --profile diag -p victory --features diagnostics --target-dir ..\victory-build-dath9`
2. Pre-build the shader cache **with the same values the game runs with** (they are part of the cache key):
   `VICTORY_NAN_SCRUB=1`, `VICTORY_WAVE_WIDE_ONLY=...` (see `laptop/scripts/play-victory.ps1`), then
   `victory.exe translate <the dump's shaders .rpf> --pipelines --jobs 10` (~35-40 min).
3. Edit the paths at the top of `laptop/scripts/play-victory.ps1` (written for `C:\vi\...` and `D:\Games\xbox-dump`) and run
   `powershell -ExecutionPolicy Bypass -File laptop\scripts\play-victory.ps1 -Fast` (or `-Fast -Lowest`: 960x540 output and
   the smallest textures, +4-7 % fps, softer).

## Files
- `laptop/scripts/play-victory.ps1`: the launcher; `-Fast` is the measured setup.
- `laptop/scripts/victory-test.ps1`: one timed run with scripted keys and frame captures (diagnostics build).
- `laptop/scripts/run-tests.ps1`: several runs in a row, each with its own switches and build.
- `laptop/scripts/move.ps1`: a walking test (W held for ~5 minutes with turns).
- `laptop/scripts/report.sh`: `bash report.sh RUN1 RUN2`: fps, frame parts, cutscenes, texture queue, card memory, RAM, warnings.
- `laptop/scripts/beast-env.txt`: the switch set the tests start from.

Written with Claude Code (Claude Opus 5.5); every number comes from a real run on the laptop above.

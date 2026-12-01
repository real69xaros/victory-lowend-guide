# VIctory on a low-end laptop: the build, what works, what doesn't, and how to test

Notes, scripts and measured results from two days of tuning **VIctory** (an open-source compatibility layer that runs
Xbox Series games on Windows) on a weak gaming laptop, so that others with small cards don't have to repeat it.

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
| | gameplay | walking (W held, turns) | notes |
|---|---|---|---|
| Start (older G-line build) | ~2.8-3.1 fps | | textures missing, milky picture |
| 28 Nov `-Fast` (`laptop-fast`) | 6.4 fps (156 ms a frame) | | rooms lit and textured |
| 30 Nov night (`-Fast`) | ~7.1-7.3 fps (138-140 ms a frame, steady median) | 142 ms median, 26 frames over 250 ms in 5 min, worst 0.42 s | 0 textures shown empty, ~450 MB less VRAM, sharper and less milky |
| 30 Nov morning (`-Fast`) | ~7.6-7.9 fps while walking (1,983-2,069 frames in 260 s vs 1,764-1,925) | 131-138 ms median, 10 frames over 250 ms | faces in cutscenes, comparison shadow samplers fixed, presents no longer wait for the submitting thread |
| **Now, 1 Dec (launcher Fast / Auto, release build)** | **~8.5-8.8 fps while walking** | **113-120 ms median, 0-1 frames over 250 ms, worst ~0.2 s** | release build, fair page-mapping lock, read-back buffer pool, lighter heap pass; the card is ~95 % busy now: this laptop is GPU-bound |

Frame times are the framelog's median of a steady stretch; walking is the 425-700 s window of the walking test
([`laptop/scripts/move-batch.ps1`](laptop/scripts/move-batch.ps1), [`walk-report.py`](laptop/scripts/walk-report.py)).
Card memory stays near 3.9-4.0 GB of the 3.37 GB budget: the freed bytes are used to keep more textures resident.

What moved the needle, in order (each against a control run, all in [results/runs.md](laptop/results/runs.md)):
1. **The Dathinel/fxceless base** instead of the older line: about 2x.
2. **`VICTORY_TEXTURE_DROP_MIPS=2`** (soldsawn / fxceless #610): textures fit on a 4 GB card.
3. **Volumetrics and ray-traced passes left out**; **`VICTORY_WIDE_MERGE=1`** (fxceless #1066): 6.4 fps on 28 Nov.
4. **CPU/GPU overlap** (`VICTORY_FILL_AHEAD_KEEP=1`): two waits a frame for GPU results gone, 230 -> 138 ms a frame.
5. **Our own card passes** (`CARD_SYNC_BATCH`, `CARD_HASH_LEN`, `CARD_HASH_WIDE`): 22 -> 5-7 ms of card time a frame.
6. **Small textures placed 4 KiB-aligned** (`VICTORY_SMALL_TEXTURES=1`): 1,144 -> 0 textures shown empty, ~300 MB less card memory.
7. **Textures kept 8 s after leaving the screen** (`VICTORY_TEXTURE_KEEP_MS=8000`): walking stutters 115 -> 26, worst 9.4 -> 0.42 s.
8. **Picture**: upload guard (no late upload over a baked skin), near-air fog cap (trustno1 #1930), NaN froxels zeroed,
   room light that settles by the clock, CAS sharpening 0.5 and a 0.03 black point.
9. **Presents go behind the queue** (`VICTORY_PRESENT_PLANES_BEHIND=1`, `VICTORY_PRESENTS_AHEAD=3`): a thread profile
   showed the game's present waiting ~92 ms a frame for our submitting thread; async present had never applied to
   presents with the interface plane. About 9% more frames while walking, stutters unchanged.
10. **Windows: hardware-accelerated GPU scheduling OFF** (6.4 -> 5.0 fps with it on). Close Discord and browsers:
   the same settings ran 4.8 or 4.0 fps depending on how much RAM Windows had paged out.

Tried and dropped, with numbers, in [docs/TRICKS.md](laptop/docs/TRICKS.md) (115 entries): frame generation at ~7 real fps
(opt-in `-FrameGen`), residency priorities, lower texture budgets, faster texture queue, render scale 0.42, shadow atlas
1024, title LOD switches, light refresh, parallel prepare, working-set pinning, finer window grids, GI pass skips.

## LowVRAM on the RTX 3050 Laptop 4 GB

`-Fast -LowVRAM` uses 960×540 output, 0.5 render scale, mip drop 4 and a 1,280 MiB texture budget. Add `-Release` to use the optimized executable and its own shader cache.

| 481-second run | Late gameplay | Steady median | DXGI local | Process dedicated | Process shared |
|---|---:|---:|---:|---:|---:|
| `-Fast -Lowest` | 6.23 FPS | 159.1 ms | 3,936 MiB | — | — |
| `-Fast -LowVRAM` | 6.24 FPS | 158.1 ms | 3,863 MiB | 3,882 MiB | 4,713 MiB |
| `-Fast -LowVRAM -Release` | 6.40 FPS | 157.4 ms | — | 3,838 MiB | 4,160 MiB |

The matched diagnostic screenshots kept the window mesh, props and lighting, with softer posters. Release used 553 MiB less shared GPU memory in the late samples, with a small frame-time improvement. The Release run had no matching capture or detailed stall trace. Each setting had one run in an indoor scene. See the [benchmark details](laptop/results/runs.md#lowvram-and-release) and [reproduction steps](laptop/docs/TESTING.md#reproduce-the-lowvram-comparison).

## Where the time goes (one ~140 ms frame, 30 Nov)
- **Thread profile (walking)**: nothing is CPU-bound. The game's job threads are idle ~63 % of the time, its main thread
  ~97 %; our submitting thread works ~64 ms a frame under one lock. Frames run one after another: the next big step is
  overlapping a frame's preparation with the previous frame's submission and copy-back.
- **Heap buffer pass every other frame, ~75 ms**: ~48,000 bindless buffer views looked at, ~70 % of them new each pass
  (views made ~31 ms). It is the heavy half of the heavy/light frame pairs while walking.
- **Card ~106 ms of work a frame**: ~99 ms the game's own shaders (Primary probe GI ~15 ms, cascade shadows ~8-10 ms,
  screen probes ~5 ms, TAA ~3 ms, then 1,000+ shaders), ~7 ms ours. They are compute work: fewer pixels barely help.
  25 of the 26 heaviest shaders already translate straight to 32-lane waves.
- **CPU preparing ~50-55 ms**, now partly overlapped with the card: copying changed title memory (~26-30 ms for ~55-60 MB,
  slowed by 2,000-7,000 page faults a frame from title memory Windows has paged out), ~3,000 refreshes a frame that find
  nothing changed (~6.7 ms).
- **Copy-back ~30 ms** on its own thread.
- Cutscene scene cuts still copy 2+ GB in one frame: not solved yet.

## Launcher

**[`launcher/`](launcher/)**, made by Real_Xaros: a window with the measured presets (Fast, Low VRAM,
Quality, Safe), every switch explained, live fps while you play, a log per session, one-click reports, and
updates built from this repository's source. Install it with one line in PowerShell:

```powershell
irm https://raw.githubusercontent.com/real69xaros/victory-lowend-guide/main/launcher/install.ps1 | iex
```

It lands on your Desktop and in the Start Menu. Details in [launcher/README.md](launcher/README.md).

![Launcher](launcher/docs/play.png)

## Using it
1. Build in an x64 MSVC developer shell with the Rust version in `rust-toolchain.toml`.

   ```powershell
   cargo build --locked --profile diag -p victory --features diagnostics --target-dir C:\vi\victory-build-dath9
   cargo build --locked --release -p victory --target-dir C:\vi\victory-build-dath9
   ```

   Build only the profiles you plan to use. The [GitHub release](https://github.com/real69xaros/victory-lowend-guide/releases/latest) also provides the Windows x64 Release executable. Extract it into the `release` subdirectory of your chosen `-FastBuildDir`.
2. Pre-build the shader cache with the same settings used for play. The launcher's **Pre-build shaders** button
   does this with your saved settings (about 6 minutes on this laptop). By hand, set the same environment the
   game will run with (the shader switches are part of the cache's key), then:

   ```powershell
   $env:VICTORY_NAN_SCRUB = '1'
   $env:VICTORY_WAVE_WIDE_ONLY = '369cbe906ea72764,2cc4c197ee29e291,6f225b641c5b0708,2da4beb386509b77,02384a60fda6f2d0'
   $env:VICTORY_CACHE_DIR = 'C:\vi\victory-cache-dath-release'
   & 'C:\vi\victory-build-dath9\release\victory.exe' translate 'D:\Games\xbox-dump\path\to\shaders.rpf' --warm all --jobs 10
   ```

   `--warm all` writes every shader into the cache; plain `translate --pipelines` only checks them and keeps
   nothing. Engines from before 30 Nov 2026 filed warmed shaders under a key the game never asked for.
   Windows 10: put `D3D12Core.dll` from Microsoft's `Microsoft.Direct3D.D3D12` 1.620.2 NuGet package
   (`build/native/bin/x64/`) in a `D3D12` folder beside `victory.exe`. Windows 10's own DirectX 12 refuses some of
   the game's root signatures and the game stops at its first frames; with the file the engine uses Microsoft's
   newer runtime (Windows 11 does not need it; the launcher does this for you).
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

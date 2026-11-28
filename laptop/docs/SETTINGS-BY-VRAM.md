# Settings by graphics card memory and RAM

Measured on a 4 GB card / 16 GB RAM only; the other rows are what the measurements and the other forks' own reports point to.
Test on your machine with `scripts/run-tests.ps1` before you trust a row. Switches marked (cache) are part of the shader cache
key: change them only together with a new pre-build.

## 4 GB card (RTX 3050 / 3050 Ti laptop, GTX 1650...), 16 GB RAM: measured
Use `-Fast` for 720p or `-Fast -LowVRAM` to reduce GPU-local use. The latter uses the same 960×540 and mip-drop settings as `-Lowest` with a 1,280 MiB texture cap. `-Fast -LowVRAM -Release` also reduced shared GPU memory in the single 481-second run. The diagnostic LowVRAM run still exceeded the 3,368 MiB DXGI budget. [Benchmarks](../results/runs.md#lowvram-and-release).

The default Fast settings are:
- `VICTORY_RENDER_SCALE=0.5`, output `1280x720` (`-Lowest`: `960x540`).
- `VICTORY_TEXTURE_BUDGET_MB=1536`, `VICTORY_TEXTURE_DROP_MIPS=2` (`-Lowest`: `4`).
- `VICTORY_LEVELS_ON_DEMAND=1` (0 made it worse here).
- Volumetrics left out: add `6f225b641c5b0708,5dc3b25986622949` to `VICTORY_SKIP_PIPELINES`.
- `VICTORY_WIDE_MERGE=1`, `VICTORY_AMBIENT=1.2`, `VICTORY_AMBIENT_AIR=1.0`, `VICTORY_BAKE_SOURCES=full` (faces).
- Windows: page file **System managed or large** (we use a fixed 40 GB); hardware GPU scheduling **off** on Optimus laptops;
  close browsers/Discord before playing (free RAM fell to 0.2-0.9 GB in runs).
- Do NOT: `VICTORY_LEVELS_ON_DEMAND=0`, `VICTORY_SKIP_WC_BACK=1` (broken picture), `VICTORY_INPLACE=1`, more helper threads.
- Builds that need 32 GB RAM (edupode / felicienradio cold-project-vi) ran out of memory here at ~2 minutes even with a 40 GB
  page file: the limit is the RAM Windows lets the card share (about half the RAM), not the page file.

## 6-8 GB card, 16 GB RAM (untested here)
- Start from `-Fast`; try `VICTORY_TEXTURE_DROP_MIPS=1`, then `0`, and `VICTORY_TEXTURE_BUDGET_MB=2048-3072`.
- Keep `VICTORY_RENDER_SCALE=0.5` at first; then try output 1920x1080 with 0.5.
- Watch the report's `card:` line: "in use" should stay under "budget". Over it, textures blink and frames stall.
- Mandy's low-memory numbers (`VICTORY_CARD_BUFFERS_MB=512`, `VICTORY_CARD_ROOM_FOR_TARGETS_MB=768`) did not help on 4 GB;
  on 6 GB they are what Mandy advises.
- soldsawn/victory-nvidia-8gb reports 8-10 fps on an RTX 4060 Laptop 8 GB with `DROP_MIPS=2` at 1080p.

## 10-12 GB card, 32 GB RAM (untested here)
- `VICTORY_TEXTURE_DROP_MIPS=0`, `VICTORY_TEXTURE_BUDGET_MB` about half the card, render scale 0.667 or 1.0.
- These machines can run the other bases: trustno1-coder/VIctory-NVIDIA (foxhound, DLSS upscaling also on RTX 30, 26-30 fps on an RTX 5070)
  and edupode/cold-project-vi (22-26 fps open world on an RTX 5070 Ti laptop). On 4 GB / 16 GB they were slower or did not run.
- Volumetrics: other forks leave them out on NVIDIA too (dark blocks on water, ~15 ms a frame).

## 16 GB+ card, 32-64 GB RAM
- Full resolution, no mip drop; frame generation (DLSS-G on RTX 40/50; FSR 3 via the forks that have it) makes sense only above ~30 real fps.

## RAM
- 16 GB: close everything else; keep the page file large. Expect ~15 GB committed by the game.
- 32 GB+: no limit seen in these tests; the bigger bases become possible.

## Windows
- Game Mode on; Settings > Display > Graphics: `victory.exe` -> High performance.
- Hardware-accelerated GPU scheduling: test both; on this Optimus laptop it cost ~20 %.
- Power: plugged in, maximum performance plan.

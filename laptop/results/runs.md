# Every measured run (RTX 3050 Laptop 4 GB, i5-12450H, 16 GB RAM, Series S, 1280x720 output unless noted)

12 minutes each. Gameplay columns: mean of the last 40 frame lines. Cutscene: frames over 200 ms in the first 6 minutes.
Freezes: frames over 0.9 s in the whole run. What each run changed:

BEAST2 / B6: base set (dath3/dath6 builds). DROP2: + TEXTURE_DROP_MIPS=2. VR1: DROP_MIPS=3 + budget 1 GB. HZ1: AMBIENT 1.2 / AIR 1.0.
KEEP1: + texture keep (dath7). METER1: GPU timing on (slower by itself). VOL1: + volumetrics skipped. LIGHT1: + LIGHT_REFRESH=1.
LIGHT2: + LIGHT_REFRESH + TEXTURE_BACK=0. F7: all of the above (control of 27 Nov evening). LOW1: 960x540 output. COPY1: + COPY_PLAIN.
FETCH2: + CARD_FETCH_INFLIGHT. WIDE1: + WIDE_COPY. PRIO1: + HELPER_PRIORITY. THR1: + priority + 6 threads. DROP3 / DROP4: DROP_MIPS 3 / 4.
MOVEF: F7 walking (W held 430-700 s). T1 / T3: trustno1/foxhound, own settings / + render scale 0.5. B9: dath9 build control.
MP1: + MASKED_PATCH. WM1: + WIDE_MERGE (= -Fast now). SEC1: + SECTION_MB=2. ALL1: MP + WM + SEC.
HAGS1 / LV1 / LV2: after enabling hardware GPU scheduling (LV: Mandy's low-VRAM numbers). NOHAGS1: GPU scheduling off again.

| Run | fps | frame ms (worst) | CPU preparing ms | copies ms / MB | GPU ms | copy-back ms | cutscene fps | card MB used / budget | freezes > 0.9 s |
|---|---|---|---|---|---|---|---|---|---|
| BEAST2 | 6.22 | 161 (185) | 58 | 30 / 84 | 67 | 33 | 3.8 | 3992 / 3368 | 16 |
| B6 | 5.92 | 169 (182) | 67 | 36 / 82 | 63 | 35 | 4.2 | 3994 / 3368 | 16 |
| DROP2 | 5.91 | 169 (196) | 67 | 35 / 80 | 61 | 35 | 3.0 | 3918 / 3368 | 29 |
| VR1 | 5.67 | 178 (221) | 73 | 39 / 79 | 58 | 38 | 3.3 | 3391 / 3368 | 10 |
| HZ1 | 4.24 | 247 (411) | 100 | 66 / 78 | 75 | 41 | 2.5 | 4007 / 3368 | 24 |
| KEEP1 | 5.50 | 186 (337) | 75 | 46 / 76 | 70 | 33 | 3.3 | 4006 / 3368 | 37 |
| METER1 | 5.21 | 193 (224) | 65 | 33 / 82 | 92 | 35 | 3.2 | 3941 / 3368 | 25 |
| VOL1 | 6.25 | 160 (177) | 57 | 30 / 74 | 66 | 31 | 2.8 | 3887 / 3368 | 29 |
| LIGHT1 | 5.16 | 296 (4153) | 77 | 46 / 84 | 73 | 37 | 3.6 | 3967 / 3368 | 19 |
| LIGHT2 | 4.92 | 208 (346) | 72 | 39 / 75 | 78 | 36 | 3.2 | 4020 / 3368 | 22 |
| F7 | 6.20 | 162 (201) | 60 | 31 / 80 | 66 | 33 | 3.8 | 3926 / 3368 | 14 |
| LOW1 | 6.45 | 155 (164) | 56 | 30 / 81 | 64 | 32 | 4.2 | 3914 / 3368 | 12 |
| COPY1 | 4.65 | 216 (280) | 77 | 54 / 69 | 109 | 27 | 3.9 | 3994 / 3368 | 18 |
| FETCH2 | 3.71 | 270 (312) | 56 | 33 / 80 | 184 | 23 | 2.9 | 3864 / 3368 | 7 |
| WIDE1 | 5.48 | 193 (420) | 74 | 40 / 77 | 71 | 36 | 3.0 | 3993 / 3368 | 52 |
| PRIO1 | 6.28 | 159 (171) | 56 | 30 / 79 | 69 | 32 | 2.7 | 3939 / 3368 | 34 |
| THR1 | 5.29 | 195 (262) | 77 | 45 / 86 | 82 | 38 | 3.9 | 3995 / 3368 | 20 |
| DROP3 | 6.29 | 159 (173) | 56 | 29 / 78 | 68 | 32 | 3.1 | 3763 / 3368 | 33 |
| DROP4 | 6.38 | 157 (170) | 56 | 30 / 80 | 67 | 32 | 3.8 | 3720 / 3368 | 12 |
| MOVEF | 6.22 | 161 (172) | 54 | 28 / 71 | 67 | 26 | 4.1 | 3846 / 3368 | 32 |
| T1 | 2.71 | 371 (507) | 43 | 15 / 84 | 316 | 35 | - | 3818 / 3368 | 0 |
| T3 | 2.69 | 372 (387) | 45 | 16 / 85 | 315 | 36 | - | 3903 / 3368 | 0 |
| B9 | 6.30 | 159 (176) | 58 | 30 / 79 | 64 | 33 | 3.3 | 3891 / 3368 | 39 |
| MP1 | 6.28 | 160 (179) | 58 | 31 / 81 | 68 | 32 | 1.9 | 3937 / 3368 | 19 |
| WM1 | 6.42 | 156 (171) | 54 | 28 / 77 | 69 | 27 | 3.9 | 3823 / 3368 | 29 |
| SEC1 | 6.38 | 157 (168) | 56 | 30 / 79 | 67 | 31 | 2.9 | 3955 / 3368 | 20 |
| ALL1 | 6.30 | 159 (171) | 57 | 29 / 82 | 67 | 28 | 2.8 | 3954 / 3368 | 18 |
| HAGS1 | 4.97 | 212 (479) | 82 | 45 / 80 | 72 | 37 | 3.6 | 3983 / 3368 | 26 |
| LV1 | 4.62 | 218 (314) | 82 | 37 / 86 | 102 | 48 | 3.7 | 3873 / 3368 | 25 |
| LV2 | 5.43 | 184 (203) | 70 | 30 / 80 | 81 | 42 | 2.5 | 3783 / 3368 | 33 |
| NOHAGS1 | 6.38 | 157 (188) | 58 | 30 / 80 | 66 | 29 | 1.7 | 3936 / 3368 | 13 |


## LowVRAM and Release

Sequential 481-second Series S runs on the RTX 3050 Laptop 4 GB and 16 GB RAM, with HAGS off and separate copies of the same warm cache and save. The release benchmark binary compiled two disabled experimental paths. The public build omits both and retains the same pipeline skip and scripted input changes.

| Preset | Last 40 world samples | Steady median | Late DXGI local | Logged >900 ms | Worst logged |
|---|---:|---:|---:|---:|---:|
| Fast + Lowest | 6.23 FPS | 159.1 ms | 3,936 MiB | 18 | 3.830 s |
| Fast + LowVRAM | 6.24 FPS | 158.1 ms | 3,863 MiB | 13 | 6.171 s |
| Fast + LowVRAM + Release | 6.40 FPS | 157.4 ms | — | — | — |

| Preset | Late private | Late process dedicated | Late process shared | Peak process shared |
|---|---:|---:|---:|---:|
| Fast + LowVRAM | 15,371 MiB | 3,882 MiB | 4,713 MiB | 5,637 MiB |
| Fast + LowVRAM + Release | 15,005 MiB | 3,838 MiB | 4,160 MiB | 4,184 MiB |

DXGI local is the median of the last 20 logged values. Process-memory columns use Windows GPU Process Memory counters, with late medians from 300 seconds onward. Steady median uses the last 20 periodic samples at 4,000–4,800 draws and below 350 ms. The long-frame count covers explicit log records from 35 to 360 seconds. Release provided periodic frame samples and process counters. Detailed stall traces and matching captures require diagnostics.

The matching diagnostic capture at frame 2,700 showed the window lattice, lighting and props in both runs, with softer posters under LowVRAM. Its worst logged stall lasted longer despite fewer logged stalls over 900 ms. The DXGI budget was 3,368 MiB. Repeat runs and outdoor coverage are still needed.

- A 1,280 MiB texture cap at 720p produced missing surfaces. With LowVRAM at 540p, lowering the cap further to 1,152 MiB saved 25 MiB of late DXGI usage and reached a different room sequence.
- The DirectStorage staging cap saved 524 MiB of late process shared memory but raised steady frame time from 158.1 to 168.9 ms and raised the count of logged >900 ms frames from 13 to 32. A shared stencil scratch experiment exercised one 1 MiB class and did not reduce whole-process usage.
- In an earlier 481-second diagnostic pair, the 48 MiB texture staging pool changed the count of logged >900 ms frames from 49 to 31 and steady median from 166.6 to 164.9 ms. Peak process shared memory rose from 4,511 to 4,995 MiB. Use the separate opt-in flag to reproduce this tradeoff. The LowVRAM comparisons used the pool off.

## Bounded texture queue selection

The queue now selects only the retries and fresh slots it can serve before sorting. The regression tests check that a bounded request returns the same prefix as a full request. On the RTX 3050 Laptop test machine, selecting 4,096 of 40,000 synthetic entries took 2.83 → 1.39 ms with every second entry a retry and 3.23 → 1.64 ms with every seventeenth entry a retry (medians of 101 pairs). The two gameplay runs reached different parts of the scene, so they did not establish an FPS change. The 0.625 render-scale trial showed missing outdoor surfaces and recorded a 12.9-second stall. Fast continues to use 0.5.

## Three additional light-probe passes

Tested the three extra skip hashes from [Dathinel #37](https://github.com/Dathinel/victory-4gb/pull/37) in two 301-second diagnostic LowVRAM runs on the RTX 3050 Laptop 4 GB. Both runs loaded the same-sized warm host pipeline library. The skip list increased from 1,036 to 1,039 entries. The median of qualifying 4,000–4,800-draw periodic samples was 169.8 ms in the control (12 samples) and 160.0 ms with the extra skips (13 samples). Logged stalls over 900 ms rose from 29 to 32. Late DXGI usage was 3,664 vs. 3,749 MiB. Frame 2,700 showed dark wall and bunk surfaces in both captures, and the player reported visible flicker during the control. The extra skips remain outside the preset. The test does not establish a stable gameplay FPS gain.

A third 301-second run used diagnostic Fast at 720p, a 1,536 MiB texture cap, mip drop 2 and resident-mip range clamping. It reached a different outdoor sequence, so comparisons to LowVRAM are descriptive. The 4,000–4,800-draw median was 162.9 ms over 14 samples, late DXGI usage was 4,000 MiB against 3,368 MiB, and the longest logged stall was 6.6 seconds. The outdoor captures still showed missing surfaces. Neither experiment met the sustained 10 FPS and graphics acceptance target.

## Write-watch lookup index

Already-queried ranges use a binary-search index while preserving the original single-query coverage rule. A synthetic test of 100,000 lookups with 128 indexed ranges took 6.40 → 1.04 ms. This test excludes insertion and kernel-query costs. The targeted Rust test run passed 21 tests with one ignored, and a 181-second diagnostic smoke run completed with no device loss logged. This does not establish a gameplay frame-time improvement.

## Periodic recheck of index-picked textures

The diagnostic logs show the game rewriting about 5,000–9,000 index-picked textures after their first upload in a 300-second run. The warning stops after 200 lines, so its `changed=` field gives the total. Some changes were only caught at the last scheduled look, about 576 frames after upload. A change after that point stays stale on the card. Two 301-second diagnostic Fast runs used the same binary with fresh cache and save copies (`laptop/scripts/recheck-ab.ps1`). A was the preset. B added `VICTORY_HEAP_RECHECK_EVERY=200` and `VICTORY_RECHECK_SOON=1`. Texture preparation time was 9 vs 11 ms, so the extra looks are cheap. B reached a different cell, though, with 19,039 vs 5,241 queue slots and 29 vs 8 cutscene readings, and the player shirt rendered partly red and white at frame 2,100. Its 3.88 vs 5.48 fps and its 11.4-second worst stall are not comparable to A. The setting stays out of the preset. `new-session-report.ps1` now reports the real changed-texture total rather than the capped warning count.

## 29 Nov: memory, fog and frame-generation tricks

Four 301-second diagnostic Fast runs on the RTX 3050 Laptop 4 GB, same binary, fresh cache and save copies (`laptop/scripts/tricks-batch.ps1`):

| Run | fps (last 40 world samples) | Card in use / budget | Peak shared | Worst stall | Stalls >0.9 s | Cutscene |
|---|---|---|---|---|---|---|
| Control | 3.22 | 4,234 / 3,368 MB | 5,270 MB | 7.6 s | 35 | 3.2 fps |
| `VICTORY_SMALL_TEXTURES=1` | 3.45 | 3,954 MB | 5,022 MB | 4.0 s | 29 | 3.8 fps |
| `VICTORY_RESIDENCY=1` | 3.40 | 4,071 MB | 4,276 MB | 2.2 s | 36 | 3.8 fps |
| `VICTORY_VI_FRAMEGEN=1` (2x) | 2.06 | 4,134 MB | 5,410 MB | 2.6 s | 13 | 1.6 fps |

- **Small textures:** 4 KiB placed alignment in shared 4 MiB heaps; 8,192 textures that would take 512 MiB committed took 176–179 MiB. The first version mixed sizes in a heap (292 MiB of heaps for 179 MiB of textures); heaps now hold one size each. Pages return after the submissions started before the texture's destruction have finished (a COM tracker attached with `SetPrivateDataInterface`).
- **Residency 1** (targets high, sampled textures low) cut shared memory by about 1 GB and the worst stall, but had a 1.3–2 fps stretch where the window went white. Mode 2 (targets high only) is under test.
- **Frame generation** (ported from felicienradio/cold-project-vi, interval cap raised from 100 to 500 ms) works, but at the 1920x1080 swap chain the GPU went from about 111 to 418 ms a frame. Not recommended on this card.
- **Fog:** the near-air cap now uses the darker of room and surface light (trustno1-coder/VIctory-NVIDIA #1930) and NaN/inf froxels are zeroed (Dathinel b36adb7f); both always on. `VICTORY_AMBIENT_SETTLE=250,3` (Dathinel 62f16b92) makes the room light follow the clock instead of 25 frames. The player reported a sharper, less milky picture in the build with the always-on fixes.
- **Picture:** `VICTORY_SHARPEN` (CAS, after vix0e0e/VIctory-LITE) and `VICTORY_DEHAZE` (black point) on the game plane only.

All new switches are opt-in through the launcher: `-SmallTextures`, `-Residency 1|2`, `-Sharpen 0.5`, `-Dehaze 0.03`, `-AmbientSettle`, `-FrameGen`.

## 29 Nov: batches 2-5 (same machine, 301 s each)

| Run | fps | Card in use | Peak shared | Stalls >0.9 s | Notes |
|---|---|---|---|---|---|
| C2 control (new build, fog fixes on) | 4.83 | 4,161 MB | 5,679 MB | 11 | 1,144 textures shown empty on average |
| Q: small textures + settle + CAS 0.5 + dehaze 0.03 | 4.41 | 3,858 MB | 5,376 MB | 24 | 0 textures shown empty |
| QR: Q + residency 2 | 3.89 | 3,908 MB | 4,676 MB | 25 | |
| QW: Q + TEXTURE_NO_WAIT=0 | 3.94 | 3,846 MB | 5,254 MB | 37 | textures 213 ms a frame, 10.2 s stall |
| G: Q + upload guard | 4.99 | 4,010 MB | 5,435 MB | 20 | 32+ late uploads skipped |
| GB: G + budget 1,280 MB | 4.46 | 4,007 MB | 5,617 MB | 15 | 52 waits for room, slow loading |
| GS: G + 384 MB / 250 ms queue | 3.58 | 4,047 MB | 5,084 MB | 25 | GPU 147 ms |
| G2: G, pow2 pool, fullest heap first | 5.07 | 3,961 MB | 5,362 MB | 21 | |
| BV: G2 + 40 bvh_skinning skips | 4.62 | 3,954 MB | 5,420 MB | 21 | |
| REL: G2 set, release build | 3.03 | n/a | 5,186 MB | 0 logged | release logs fewer lines |
| G3: G2 with 1 MiB heaps | 4.84 | 3,738 MB | 4,449 MB | 22 | the launcher's -Fast default now |
| LD: G3 + LOD 0.35, cull 2.5, vehicle 0.5, shadows 1024 | 3.07 | 4,065 MB | 5,099 MB | 35 | draws rose in this scene |

Single runs reach different parts of the opening, so fps differences under about 0.5 are noise; card memory and empty-texture counts are steadier.

## 29 Nov: batches 6-8

| Run | fps | Card in use | Peak shared | Stalls >0.9 s | Notes |
|---|---|---|---|---|---|
| P: G3 + 9 GB hard working-set minimum | 0.7-1.9 (cut short) | | | | page faults 20,000-85,000 a frame |
| G4: G3 again, right after P | 3.96 | 3,886 MB | 4,644 MB | 37 | about 48,000 faults per long frame: RAM still paged out |
| U: G3 + list upload pool | 4.91 | 3,889 MB | 5,100 MB | 16 | copies 48 ms |
| W1: G3 + 1 MiB windows + tails | 4.03 | 4,066 MB | 5,320 MB | 32 | copies 169 MB a frame |
| W2: G3 + 256 KiB windows + tails | 4.19 | 3,945 MB | 4,326 MB | 23 | windows 1,965 MB (-770), copies 251 MB a frame |

Page faults follow the copy time closely (about 3,500 faults: 30 ms; 6,000-7,600: 55-80 ms). They come from title memory Windows has trimmed: of 15 GB private, 6-7 GB is in RAM.

## 29 Nov: batch 9, CPU/GPU overlap

With the relay on, the frame still waited twice for the card: two title buffer copies (2 KiB and 20 KiB) read what an earlier submission's shaders wrote, into memory no shader writes. The host does such copies on the CPU, so it waited for the flights to land first. Reading ahead of flights already existed for these copies, but it turned itself off for the rest of the run the first time a read missed a flight's write (a warning in every log). `VICTORY_FILL_AHEAD_KEEP=1` keeps it on: such a copy takes the GPU's result of the frame before.

| Run | Waits for title memory reads | ms a frame (last 12 samples) | fps | Copies | Stalls >0.9 s |
|---|---|---|---|---|---|
| G5 (G3 set) | 115.7 ms a frame | 230 | 3.58 | 85 ms | 27 |
| K (G3 + `FILL_AHEAD_KEEP=1`) | 0 | 138 | 5.64 | 40 ms | 25 |

Captures at frames 1800 (yard cutscene) and 2400 (cell window, 7.3 fps / 137 ms in the corner box) show the scene drawn correctly. The launcher's `-Fast` now sets it.

## 29 Nov: batch 10, GPU-side cuts on the K set

After the overlap fix the card is the limit: 120 ms a frame of lists (92% busy by its own clock), 98 ms of them the title's lists (mostly compute: the largest single list 12.6 ms with 65 compute pipelines) and about 22 ms ours (copies sent up, hashed and compared).

| Run | ms a frame (last 12) | fps | Card wait on the landing thread |
|---|---|---|---|
| K (reference) | 138 | 5.64 | 88 ms |
| A4: anisotropy 4x | 148 | 5.30 | 95 ms |
| SH: shadow atlas 1024 | 148 | 5.34 | 85 ms |
| RS: render scale 0.42 | 151 | 4.92 | 94 ms |

None beat K: the card's time does not follow the pixel count.

## 29 Nov: batch 11, our own card passes

| Run | Send-and-hash lists | Compare lists | Usual frame (framelog means) | fps |
|---|---|---|---|---|
| K2 (K set) | 12.0-13.6 ms | 7.8-9.4 ms | 129-145 ms | 5.14 |
| CB: + `CARD_SYNC_BATCH=1` | 6.1-6.6 ms | 8.5-9.3 ms | 140-157 ms | 5.50 |
| CH: + `CARD_HASH_LEN=1` + `CARD_HASH_WIDE=1` | 2.2-3.3 ms | 2.1-3.6 ms | 108-140 ms | 5.79 |

Captures at frames 2100 and 2400 match; the corner box shows the card at 73-75 % instead of 87-90 %. The three switches are now in the launcher's `-Fast` set.

## 29 Nov: render target census, release build, frame generation again

- Census (new memory-line entry): 738 render targets, depth and unordered-access textures with host copies take 1,174 MB on the card and lie in 1,108 MB of distinct title memory, so aliasing by address would give back about 60 MB. Largest: a 3840x2160 depth target (63 MB) and two 3840x2160 RGBA8 targets (31 MB each) of the 4K interface plane, six 2048x2048 targets with 12 levels (21 MB each); the rest 1-16 MB each.
- Release build of the current tree on the current set: 135 ms a frame over the last 20 samples against 139 ms for the diagnostics build.
- Frame generation 2x with the pacer's lists sent as flights (a ring, reused after their submission finished) and 74 search shifts instead of 274: real frames 143 ms against 139 ms without it; 2,079 frames made for 1,800 real ones shown. Now in the -Fast set (`-NoFrameGen` turns it off).

## 29 Nov: batch 12 and VIctory-LITE review

Batch 12 (current set, no frame generation): control F2 139 ms (framelog means 98-136 ms); `WIDE_REFRESH=1` 185 ms (preparing 62-80 ms); `+WIDE_BACK=1` 149 ms; `+PARALLEL_REFRESH=1` 223 ms. Dropped.

VIctory-LITE code review: its v5 "-40 ms GPU" is the 41 bvh_skinning + 4 light-probe skips (no gain / black surfaces here); v5.3's gain is CARD_BUFFERS_MB 256 -> 512 (ours is 1024). Ported its placed-view normalisation and a length-only raw view clamp; a 301 s run on the current set was stable at 140 ms.

## 29 Nov: named card profile, GI skips, wave lowering

Card time by pipeline with names (per frame, metering on): CS_Primary_RegisterAllocationRequests 4.2 ms, CS_Primary_PrefilterAndIntegrateIrradianceSH 3.8, CS_Primary_SpatialFilter 3.0, CS_TAA2_Resolve 2.9, CS_Primary_ShadeCopy 2.8, CS_ScreenProbes_TemporalResolve_ReflectiveCaustics 2.6, MS_VS_TransformD 2.4, MS_VS_CascadeShadows_draw 2.3, then a long tail (cascade shadows about 8-10 ms in all, screen probes about 5 ms, Primary probes about 15 ms).

Batch 13: skipping the screen-probe BVH traces and ray-request evaluation left the title's lists at about 105 ms and brought flicker; skipping Primary ShadeVerify and SpatialFilter gave 73-95 ms of title lists in some samples with a correct capture, but that run was under RAM pressure (0.5 GB free).

Wave lowering: `victory translate --warm` of the 26 heaviest hashes with `VICTORY_WAVE_WHY=1`: 25 translate straight to 32-lane waves; one retries and takes the exact "without skips" 32-lane form. The barrier-using wave-wide form is limited to the five `VICTORY_WAVE_WIDE_ONLY` programs, none of them in the heavy list. The remaining card time is the translated code itself, not the wave form.

## 29 Nov: walking test (W held 420-700 s, a turn every 10 s, 720 s runs)

| Run | Standing median | Walking median | Walking prep / copies | Frames >250 ms walking | >0.9 s | Worst |
|---|---|---|---|---|---|---|
| MV0 (-Fast set, keep 2 s) | 138 ms | 149 ms | 60 / 31 ms (66 MB) | 115 | 2 | 9.4 s |
| MVK (+ `TEXTURE_KEEP_MS=8000`) | 140 ms | 142 ms | 50 / 26 ms (56 MB) | 26 | 0 | 0.42 s |

Turning the camera let textures go after 2 s off screen; coming back uploaded them again. With the small-texture pool there is room to keep them 8 s. Walking captures at frames 4200 and 4800 show the cell fully loaded at 7.0-7.2 fps.

## 30 Nov: walking test, keep 20 s and light refresh

| Run | Standing median | Walking median | Walking draws | >250 ms | >0.9 s | Worst | Card MB |
|---|---|---|---|---|---|---|---|
| MVK (keep 8 s, the -Fast default) | 140 | 142 | 4,493 | 26 | 0 | 0.42 s | 3,949 |
| MV20 (keep 20 s) | 150 | 135 | 2,802 | 123 | 2 | 1.6 s | 4,132 |
| MLR (keep 8 s + `LIGHT_REFRESH=1`) | 152 | 153 | 4,465 | 166 | 1 | 1.26 s | 4,098 |

`laptop/scripts/walk-report.py` prints these from a walking-test log.
| MLOD (keep 8 s + LOD 0.35, cull 2.5, vehicle 0.5) | 145 | 153 | 4,560 | 137 | 3 | 12.2 s | 4,083 |
| M540 (keep 8 s + 960x540 output) | 137 | 142 | 4,586 | 15 | 0 | 0.32 s | 3,980 |
| MSK (skin fixes, cold cache) | 152 | 143 | 4,462 | 25 | 0 | 0.44 s | 3,822 |
| MVK2 (keep 8 s, control, same night) | 141 | 146 | 4,465 | 37 | 0 | 0.41 s | 4,013 |
| MAP (keep 8 s + `ASYNC_PRESENT=1`) | 135 | 142 | 4,469 | 13 | 0 | 0.38 s | 3,974 |
| MHP (keep 8 s + `HELPER_PRIORITY=1`) | 135 | 145 | 4,422 | 18 | 0 | 0.43 s | 3,988 |
| SAP (skin + #3845 build, async present; cache missed) | 134 | 141 | 4,487 | 39 | 0 | 0.49 s | 3,883 |
| SAPH (SAP + helper priority; cache missed) | 136 | 142 | 4,514 | 7 | 0 | 0.29 s | 3,835 |

Stutter counts vary a lot between runs with the same settings (13-39); medians move by a few ms.

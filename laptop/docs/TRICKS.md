# VRAM, fps and picture tricks: tested, kept, dropped, next

Machine: RTX 3050 Laptop 4 GB (D3D12 budget about 3.37 GB), i5-12450H, 16 GB RAM, Series S profile.
Status: **kept** (in the preset or a launcher switch worth using), **opt-in** (works, trade-off), **dropped** (tested, lost),
**next** (not tested yet), **n/a** (does not apply here). Numbers are from `laptop/results/runs.md`.

## VRAM

| # | Trick | Status | Evidence / why |
|---|---|---|---|
| 1 | 4 KiB placement of small textures in shared heaps (`-SmallTextures`) | opt-in, likely kept | 512 -> 179 MiB for 8,192 textures; card 4,234 -> 3,954 MB |
| 2 | Power-of-two size classes, fullest heap first | kept | 16 classes: 384 MiB of heaps for 181 MiB; pow2: 244 MiB for 233 MiB |
| 3 | Lower texture budget once small textures are placed (1,536 -> 1,280 MB) | dropped | 52 'no room' waits, slow loading, more flicker |
| 4 | Residency priority 1: targets high, sampled textures low (`-Residency 1`) | opt-in | shared memory -1 GB, worst stall 7.6 -> 2.2 s, but a 1-2 fps stretch |
| 5 | Residency priority 2: targets high only (`-Residency 2`) | opt-in | peak shared 5,376 -> 4,676 MB, fps not better |
| 6 | Drop top mip levels (`TEXTURE_DROP_MIPS=2`) | kept | textures fit, rooms lit |
| 7 | Drop 4 levels (`-Lowest` / `-LowVRAM`) | opt-in | about 200 MB less, blurrier |
| 8 | Drop 1 or 3 levels | dropped | 1: does not fit; 3: textures fail |
| 9 | Texture budget 1 GB without small textures | dropped | missing surfaces |
| 10 | 960x540 output (`-LowVRAM`) | opt-in | 3,863 MiB, fewer long frames |
| 11 | Render scale 0.625 | dropped | missing outdoor surfaces, 12.9 s stall |
| 12 | Texture keep window (`TEXTURE_KEEP_MS`) | kept | no white arms or red faces while streaming |
| 13 | Resident mip range clamp (`-ResidentMips`) | opt-in | DXGI 4,053 -> 3,858 MiB, same fps |
| 14 | Staging buffer pool (`-TexturePool`) | opt-in | fewer long frames, +484 MiB shared |
| 15 | Card buffers 512 MB | dropped | copy-back 27 -> 56 ms |
| 16 | Stencil scratch sharing | dropped | process VRAM rose |
| 17 | DirectStorage full staging accounting | dropped | slower steady frames |
| 18 | Tight committed alignment (driver feature) | n/a | the 3050 driver refuses it for committed resources |
| 19 | Runtime BC compression of the 327 MiB of plain textures | next | yuzu-style; small gains reported, GPU cost |
| 20 | Depth twins sharing scratch (Marvisak #2162, about 325 MB) | next | check whether this tree already has it |
| 21 | Evict rebuildable textures (Marvisak #3848) | next | large patch |
| 22 | No full mip chain for committed fallbacks (cool_fox PR #164) | next | small to medium patch |
| 23 | Skin bakes allowed to 95% of the budget (monte-alt/vesper 23d3cc21) | next | black skin when over budget |

## RAM

| # | Trick | Status | Evidence / why |
|---|---|---|---|
| 24 | Close Discord, browsers and other apps before playing | kept | about 3 GB back; 0.6 GB free caused paging stalls when turning |
| 25 | Fixed 40 GB page file | kept | no out-of-memory |
| 26 | Lazy commit (Marvisak #3438) | dropped | saves commit charge, not RAM in use |
| 27 | In-place copies (`INPLACE`) | dropped | no RAM saved |
| 28 | WDDM shared memory trims (VIctory-LITE) | next | 1.0-1.3 GB claimed, no paired runs |

## fps and frame time

| # | Trick | Status | Evidence / why |
|---|---|---|---|
| 29 | Half render scale (0.5) | kept | GPU 205 -> 68 ms |
| 30 | Ray-traced passes and volumetrics skipped | kept | 5.50 -> 6.25 fps |
| 31 | Parallel copy-back merge (`WIDE_MERGE`) | kept | 6.42 fps, copy-back 33 -> 27 ms |
| 32 | Heap locks, worker, lookup cache and the rest of the overnight set | kept | |
| 33 | Bounded texture queue | kept | queue 2.8 -> 1.4 ms |
| 34 | Write-watch lookup index | kept | 6.4 -> 1.0 ms per 100k lookups |
| 35 | Copy batching (`-CopyBatch`) | opt-in | no measured gain yet |
| 36 | Hardware GPU scheduling off | kept | 4.97 (on) vs 6.38 fps (off) |
| 37 | Release build (skip list works there in this tree) | inconclusive | one run 3.03 fps, same shader count; Codex measured +2.5% before |
| 38 | Title LOD/cull/shadow switches (Marvisak #3817, ported) | opt-in | prison: draws 3,589 -> 3,908, 4.84 -> 3.07 fps; try outdoors |
| 39 | 40 `bvh_skinning` passes skipped (VIctory-LITE v5), light-probe skips left out | dropped | 4.62 vs 5.07 fps, GPU 91 vs 78 ms |
| 40 | Frame generation 2x (`-FrameGen`) | dropped here | GPU 111 -> 418 ms at the 1080p swap chain |
| 41 | Frame generation at a lower internal size | next | would cut the 1080p cost |
| 42 | Light-probe skips (Dathinel #37) | dropped | black surfaces |
| 43 | Heat-haze skip | dropped | no gain |
| 44 | Decal defrag left out (cold-project-vi) | n/a | NVIDIA already refuses that pipeline here |
| 45 | `LIGHT_REFRESH`, `ASYNC_PRESENT`, `PARALLEL_REFRESH`, `WIDE_COPY`, `WIDE_THREADS=6`, `HELPER_PRIORITY`, `MASKED_PATCH`, `SECTION_MB` | dropped | each lost in its own run |
| 46 | Card memory compares kept on the card (`CARD_BUFFERS_MIN_KB=64`) | next, risky | +64 KiB per copy at 4.1/3.3 GB |

## Picture: milky look, rainbow skin, flicker

| # | Trick | Status | Evidence / why |
|---|---|---|---|
| 47 | Ambient stand-in 1.2, air cap 1.0 | kept | less milky than defaults |
| 48 | Near-air cap bounded by the surface seen (trustno1 #1930) | kept, always on | player: sharper, less milky |
| 49 | NaN/inf froxels zeroed (Dathinel b36adb7f) | kept, always on | black and white patches in the air |
| 50 | Room light settles by the clock (`-AmbientSettle`) | kept in the preset set | fog cap lagged 4-6 s at 5 fps |
| 51 | Ray-marched in-scatter held to room light (Dathinel #15, `AMBIENT_MARCH`) | next | veil 7/10 -> 0/3 runs on a 3050 4 GB; needs a hand port |
| 52 | CAS sharpening of the game plane (`-Sharpen 0.5`) | kept in the preset set | player: sharper |
| 53 | Black point (`-Dehaze 0.03`) | kept in the preset set | lifted shadows look milky |
| 54 | `TEXTURE_NO_WAIT=0` | dropped | textures 213 ms a frame, a 10.2 s stall |
| 55 | Uploads kept off card copies (Xeltax `COPY_DEST_KEEP`) | next | shirt clean 4/4 vs 2-3/9 |
| 56 | cold-project-vi 62bba055 | n/a | upload buffer reuse, not zeroing |
| 57 | Zero-byte constant views not read as 256 bytes of garbage (619b2dc5) | n/a | already in this tree |
| 58 | Indirect records over budget held steady (cool-fox-12gb `INDIRECT_REST`) | next | flicker |
| 59 | Shared shader memory initialised (edsuuu `LDS_INIT_HOIST`) | next | flicker |
| 60 | Periodic recheck of index-picked textures | dropped for now | inconclusive A/B |
| 61 | Upload guard: uploads re-checked at submission under a D3D12 predicate (`-UploadGuard`) | kept in the preset set | 32+ late uploads over host-written textures skipped per 5 min; best fps of batch 3 (4.99) |
| 62 | Upload overlap tracing (`-TraceUploadOverlaps`) | opt-in | diagnostics only |
| 63 | Haze from refused permlane shaders (neverlone f2869bec) | n/a | those three shaders are made here |
| 64 | Faster texture queue (384 MB / 250 ms a frame) | dropped | GPU 147 ms, frames to 580 ms, loading not faster (game copies are the limit) |
| 65 | Textures shown empty for want of room, as a flicker metric | kept | control 1,144 on average, 0 with small textures |
| 66 | 1 MiB small-texture heaps instead of 4 MiB | kept | 396 MiB of heaps for 321 MiB (640 MiB committed); card 3,738 MB, the lowest of all runs |
| 67 | Working set pinned with a 9 GB hard minimum (`pin-ws.ps1`) | dropped | page faults 3-7k -> 20-85k a frame, 0.7-1.9 fps: the rest of a 16 GB system is squeezed |
| 68 | List upload pool (Mskh cool_fox e67fe80, `VICTORY_LIST_UPLOAD_POOL=1`) | -Fast default since 30 Nov (see 117) | about 100 buffers / 5 MB reused per window; 4.91 fps, 16 stalls, within run noise |
| 69 | Window grid 1 MiB + tails (`VICTORY_WINDOW_KB=1024`, `WINDOW_TAILS=1`) | dropped | windows 2,442 MB, copies 95 -> 169 MB a frame |
| 70 | Window grid 256 KiB + tails | opt-in for low RAM | windows -770 MB, peak shared 4,326 MB, but copies 251 MB a frame (4.19 fps) |
| 71 | Close other apps (RAM state) | kept | the same settings ran 4.84 fps or 3.96 fps depending on how much RAM Windows had paged out before the run |
| 72 | Frame generation 2x with the pacer sent ahead and a 74-shift search | opt-in (`-FrameGen`) | player: worse at about 7 real fps (guesses visible, input later); real frames 139 -> 143 ms (was +300 ms with the synchronous pacer); 2,079 frames made for 1,800 real: about twice as many shown |
| 73 | CPU/GPU overlap: reads ahead of flights kept on (`VICTORY_FILL_AHEAD_KEEP=1`) | **kept, -Fast default** | the 2 waits a frame for title buffer copies of GPU results went 115.7 -> 0 ms; 230 -> 138 ms a frame, 3.58 -> 5.64 fps; frames 1800 and 2400 correct |
| 74 | Anisotropy capped at 4x (`VICTORY_MAX_ANISO=4`) | opt-in | 148 vs 138 ms a frame, within noise |
| 75 | Shadow atlas 1024 (`VICTORY_LOW_SHADOWS=1024`) on the K set | dropped | 148 ms |
| 76 | Render scale 0.42 on the K set | dropped | 151 ms; the card's wait did not shrink: its 120 ms a frame are compute work (98 ms the title's lists, 22 ms ours), not pixels |
| 77 | Our card passes: `CARD_SYNC_BATCH=1` + `CARD_HASH_LEN=1` + `CARD_HASH_WIDE=1` | **kept, -Fast default** | send-and-hash 13 -> 2-3 ms, compare 8-9 -> 2-4 ms of the card a frame; usual frame 108-140 ms; GPU 87 -> 74 %; captures correct |
| 78 | Render target aliasing by title address | dropped before writing | census: 738 targets, 1,174 MB on the card over 1,108 MB of distinct title memory: about 60 MB to gain |
| 79 | Release build on the current set | not adopted | 135 vs 139 ms (within noise); diagnostics needed for -Report and captures |
| 80 | Parallel preparing: `WIDE_REFRESH`, `+WIDE_BACK`, `+PARALLEL_REFRESH` | dropped | 185 / 149 / 223 ms vs 139 ms: preparing grew (contention) |
| 81 | Placed-view normalisation (VIctory-NVIDIA 4eead678/144aca0f via VIctory-LITE f2340228) | kept, always on (`VICTORY_PLACED_NORMAL=0` off) | stops the placed-shape table growing on padding garbage (long sessions); 301 s run stable, 140 ms |
| 82 | Raw buffer views cut to the buffer's end (`VICTORY_RAW_VIEW_CLAMP=0` off) | kept, always on | invalid descriptors past the end; offsets off the 16-byte grid left as before |
| 83 | VIctory-LITE TARGET_SWEEP | not ported | census: 712 targets, 0 placed, 0 idle 30 s: nothing to free in this scene |
| 84 | VIctory-LITE other switches (idle trims, CARD_AWAKE, LIBRARY_IDLE_MS, ...) | not ported | code review: idle memory only, or no effect as written; LITE's fps came from the bvh_skinning/light-probe skips |
| 85 | Shader names in the log (`VICTORY_SHADER_NAMES=1`) | kept (diagnostic) | maps the card meter's hashes to names; the table itself is not in the repo (it lists the game's own shader names; make it locally with this switch) |
| 86 | Skip screen-probe BVH traces + ray-request evaluation | dropped | title lists unchanged (~105 ms), flicker seen by the player |
| 87 | Skip Primary probe ShadeVerify + SpatialFilter | dropped | repeated with a matched control (9 GB free): title lists 87-103 vs 73-100 ms, 156 vs 160 ms a frame: noise |
| 88 | Cheaper wave64 -> wave32 lowering | not needed | of the 26 heaviest shaders, 25 translate straight to wave32 and one takes the exact "without skips" form; the wave-wide (barrier) form is used by 5 programs, none hot |
| 89 | Streamed-out textures kept 8 s (`VICTORY_TEXTURE_KEEP_MS=8000`) | **kept, -Fast default** | walking test: frames >250 ms 115 -> 26, >0.9 s 2 -> 0, worst 9.4 -> 0.42 s, median 149 -> 142 ms; captures correct |
| 90 | One test at a time (named mutex in variant-run.ps1) | kept | two batches had started the game twice |
| 91 | cool_fox #164 compact committed mip fallback | not ported | needs cool_fox's held-levels system, absent from this tree |
| 92 | Textures kept 20 s | dropped | walking: >250 ms 123 (vs 26 at 8 s), worst 1.6 s, card 4,132 MB; it reached a lighter part of the route (2,802 draws), which looked smoother |
| 93 | `VICTORY_LIGHT_REFRESH=1` again (on the current set) | dropped | walking 153 vs 142 ms, >250 ms 166 vs 26, and the player saw wrong shadows and lighting (buffers left stale) |
| 94 | Tejvardhan-717/Project-VIsion | nothing to port | launcher over jmehru/victory-amd-rx9070 aae8d6c; its settings (HOLD/PATCH, WINDOW_KB 256 + tails, RT miss) are ones tested here; numbers are on an RTX 4050 6 GB |
| 95 | LOD 0.35 + small cull 2.5 + vehicle LOD 0.5 on the walking test | dropped | indoors: draws 4,560 vs 4,493, >250 ms 137 vs 26, a 12.2 s stall |
| 96 | 960x540 output alone on the current set (cold-project-vi 0.3.51: 720p cost the CPU 20 ms) | not adopted | walking 142 vs 142 ms, standing 137 vs 140, >250 ms 15 vs 26: no 20 ms here, softer picture; `-LowVRAM` keeps 540p |
| 97 | `VICTORY_ASYNC_PRESENT=1` again, on the current set | kept, but it never applied until 114 (two-plane presents ran the old way) | walking >250 ms 13 vs 37 (control run the same night), standing 135 vs 141 ms, walking 142 vs 146 |
| 98 | `VICTORY_HELPER_PRIORITY=1` again | kept with 97 | walking >250 ms 18 vs 37, standing 135 ms |
| 99 | Harness: copies removed even when a run fails | kept | 17 copies left by failed runs had filled the disk (6.75 GB) |
| 100 | Shader cache warm-up must set `VICTORY_VIEW_LIMIT=999999` (and `VICTORY_HOST_WAVE=32`) | kept (scripts) | the key includes the host view-heap limit: warmed without it, every runtime lookup missed (hits 0, misses 2,667) |
| 101 | Skin build (Marvisak #1696, NVIctory bake sources, #3845) + warmed cache + async present + helper priority | kept (-Fast default) | three walking runs with async present: >250 ms 13 / 7 / 21 vs 37 without; median 142-149 ms (no change); cache hits 2,664, misses 3 |
| 102 | Fayberr/Victory-United shader optimiser passes (MEM_FWD, LICM, BARRIERS, SPEC_LICM) | not ported | its opt.rs base differs by ~1,300 lines; the card is ~27 of ~145 ms here, so even a big shader gain would barely show |
| 103 | Victory-United fuller-heap packing (`VICTORY_POOL_FULLEST`), texture size cap | not ported | no such pool in this tree; our small-texture pool already packs fullest-first |
| 104 | Head blend-shape map made early (VIctory-NVIDIA #703 via Versus) | kept | the face pipeline is built ~70 s before its first use (it was made late, faces missing in some cutscenes); walking run: standing 132 ms (best so far), walking 142 ms, >250 ms 16; cutscene frames correct |
| 105 | `VICTORY_INPLACE=1` (title memory windows read in place, no copy) on the walking test | dropped | walking 146 vs 142 ms, >250 ms 27 vs 16, copies 49 vs 52 MB a frame |
| 106 | Comparison static samplers keep their comparison as the reduction (Marvisak #2983 via Steenax6/VIctory-NVID 27b4069f) | kept | a sampler decoded with the minimum reduction became a maximum one, which compares nothing; no visible change on the walking route; walking 149 / 142 ms over two runs (noise) |
| 107 | A list's small first scratch chunk served by a larger kept one (Steenax6/VIctory-NVID 51218cdc); `VICTORY_SCRATCH_SPARE_MB` (default 128 here, theirs 512) | kept | fewer upload buffers made a frame; walking 142 ms, >250 ms 20 |
| 108 | Heap buffer pass timed (`heap buffers 0.5 passes ~40 ms` on the frame line) | finding | the marked pass runs every other frame, ~75 ms a pass over ~48,000 slots (70% hold a new record each pass): plan ~9 ms, slot loop ~60 (views made ~31, host copies found ~7), spans ~7, refreshes ~1; it is the heavy half of the heavy/light frame pairs |
| 109 | Heap pass bookkeeping: integer hasher, a slot listed once under its table entry | kept (no speed change) | listings 1.09 M -> 0.49 M for ~180,000 views (memory); slot loop unchanged, so hashing was not the cost |
| 110 | `VICTORY_HEAP_PASS_SKIP_TABLED=1`: leave slots tables read lately to their draws | opt-in, no gain | only ~2,300 of ~48,000 slots a pass are tables' (the rest are bindless buffer views the title writes anew each frame); walking 144 vs 145 ms |
| 111 | Thread profile of the walking test (`VICTORY_PROFILE=1`, 440-640 s, symbols from the build's PDB) | finding | nothing is CPU-bound: title job threads idle 63 %, title main 97 %, our submit worker on a processor 43 %. The title's present waits ~92 ms a frame in `queue::release_held_now` for the `RELEASING` lock that the submit worker holds while it submits (~64 ms of work under it, plus ~22 ms of condvar waits in `execute_late`), and ~48 ms in its own fence wait for that frame's GPU work, which lands after copy-back. Frames run one after another, not overlapped: the next big lever is to let frame N+1's preparation start while frame N's submission and copy-back run. Async present only applies when no earlier present is still held, which at ~140 ms a frame is rarely the case |
| 112 | `VICTORY_LATE_WAIT_LISTS` 512 / 1024 (lists in the air before a settle, 256 now) | dropped | the one settle a frame goes, but walking >250 ms 170 / 83 vs ~16, same median |
| 113 | `VICTORY_PRESENTS_AHEAD=2/3` alone | no effect | presents with the interface plane never went behind (see 114) |
| 114 | `VICTORY_PRESENT_PLANES_BEHIND=1`: a held present carries the interface plane, so composed presents go behind the queue too | kept with ahead 3 (-Fast default) | frames rendered 430-690 s: controls 1,764-1,925; ahead 1: 2,120 / 2,133 (130 ms) but >250 ms 105 / 110; ahead 3: 1,983 / 2,069 (131-138 ms), >250 ms 10 / 10. Captured frames take the old path, so the held path's picture is checked by playing |
| 115 | Harness: walking tests use the shader cache in place (`VICTORY_CACHE_SHARED`) | kept | the disk ran full with 2.4 GB copies |
| 116 | `host::moment()` (the last-use stamp of every texture and title-memory lookup) on the system tick instead of the performance counter | kept | the clock read took ~8.6 ms a frame over all threads (profile); walking 1,950 frames (noise range) |
| 117 | List upload pool again, now that flights land on their own thread | kept (-Fast default) | the late-wait thread spent ~20 ms a frame in driver frees of list uploads (`DestroyAllocation2`); with the pool: 0 allocations, 2,133 / 2,042 walking frames vs 1,950-2,069, 127 / 133 ms, >250 ms 10 |
| 118 | Steenax6/VIctory-NVID aaefe386: one host copy per physical page (clothes and hair triangles a frame late while moving) | not ported yet | 2,500 lines on files this tree lacks (host/alias.rs, pages.rs, card_copy.rs) |
| 119 | `VICTORY_LEVELS_ON_DEMAND=0` (Steenax6 made it opt-in again: frame times scattered while turning on their card) | dropped here | straight walk: 128 ms, same; continuous turning test (W + turn every second, 420-700 s): 167 vs 134 ms, >250 ms 63 vs 9, card 4,068 vs 3,960 MB |
| 120 | Harness: `move-batch.ps1 -Turn` (turn every second while walking) | kept | with the current -Fast set turning runs 134 ms, about the walking median |
| 121 | The host heap's `made` lock striped 64 ways (slot i at i/64 of stripe i%64; stale slots of other stripes made null after the own stripe is let go) | kept | profile: `HostHeap::mirror` 52 ms a frame over all threads, 20 ms of it waiting for the one lock over ~1 M slots; walking 2,237 frames (vs 2,042-2,133), 123 ms, >250 ms 12; frames correct; 40 descriptor tests pass |
| 122 | `VICTORY_RETIRE_LEAN=1`, and with `VICTORY_REAPER=1` (retire lock: 3.7 ms a frame waited before striping) | not adopted | on the striped build: 2,181 / 2,135 walking frames vs 2,237, 127-128 ms |
| 123 | `VICTORY_HEAP_PASS_EVERY=2` (the heap buffer pass in every other frame, as before presents went behind: it now runs every frame, ~55 ms a frame) | dropped (opt-in switch kept) | walking 1,832 frames, 148 ms: worse |
| 124 | Crash log of 30 Nov | watching | 2 device losses in ~19 runs: 04:10 old build, DXGI 0x887A0020 at frame 143; 11:25 striped build, GPU timeout (nvlddmkm 153 TDR + 14) ~6 min in. Not tied to one change yet |
| 125 | `VICTORY_HEAP_PASS_THREADS=4`: the heap buffer pass makes its views on 4 threads, its bookkeeping stays in slot order on one | kept (-Fast default) | the pass runs on the title's recording threads (~50 ms a frame); slot loop 41 -> 29 ms a pass, walking frames (410-710 s) 2,406 vs 2,178 / 2,262, 122 ms median, >250 ms 11, frames correct, no driver errors |
| 126 | `VICTORY_HEAP_PASS_THREADS=8` vs 4 | 4 kept | 4 again: 2,434 frames, 120 ms; 8: 2,217 frames, 130 ms, >250 ms 21 (the i5-12450H has 4 performance cores; a build ran during that run's start-up) |
| 127 | Whiplash NVIDIA (another VIctory fork; built from source, its own `play` defaults at its lowest: Series S, DLSS off, 720p, no cap; same save and walk) | compared, not adopted | ~2.0 fps (~505 ms) vs ~8.3 fps here; VRAM 3,922 vs 3,763 MB, shared 5,820 vs 4,917 MB, process RAM 18.7 vs 16.0 GB; player: textures missing, picture a bit sharper (it renders the scene at 1280x720; this build at 0.5 of it). Ported from its idea: a fast hash for hot maps (`fast.rs`) |
| 128 | `VICTORY_BAKE_SOURCES_MB=512` (skin-bake draws upload 512 MB of their own textures first, was 64) | kept (launcher presets, -Fast) | diner cutscene: with 64 the waitress's and background faces were black/red (also with the Safe set), with 512 faces correct (sources uploaded 77 vs 27). A/B on the same new build: 64 MB 2,166 frames / 124 ms / >250 ms 13; 512 MB 2,342 frames / 128 ms / 13: no cost (an earlier 512 run's 2,208 / 35 was noise) |
| 129 | Fast hash for hot maps (`fast.rs`; the skin-bake lookup each draw hashed a shader-hash string with SipHash, ~2.4 ms a frame) | in the engine | in the same run as 128 |
| 130 | F1 cycles the stats box (full / fps / hidden) when the game window is in front; `VICTORY_FPS_COUNTER` in the launcher | added | the scripted presses came while another window had focus, so the toggle is not verified yet |
| 131 | `VICTORY_SYNC_BESIDE=1` (the view-heap sync on its own thread beside the preparing; ~23 ms a frame of the submitting thread in the profile) | no gain, not adopted | active (submitting thread waited 1-8 ms for it, its copies 34 -> 26 ms) but walking frames 2,215 vs 2,220: the submitting thread is no longer the only pace-setter |
| 132 | `VICTORY_JOIN_COPIES=1` (adjacent title-memory copies joined; Whiplash default) | kept (presets, -Fast) | walking frames 2,354 / 2,319 (123-127 ms, >250 ms 11 / 10) vs controls 2,220 / 2,221 / 2,342 (128-132 ms): ~3% |
| 133 | `VICTORY_JOIN_PARTS=8` (Whiplash default; 1 here) | no gain | 2,168 frames, 131 ms |
| 134 | `VICTORY_PRESENTS_AHEAD=4` / `VICTORY_HEAP_PASS_THREADS=6` on the 1.3.1 set | no clear gain | 2,376 / 2,300 walking frames vs 2,319 / 2,354: within noise; 3 and 4 stay |
| 135 | `VICTORY_JOIN_COPIES` turning test: today's set vs Safe while turning (60 consecutive frames) | finding | no one-frame flashes in either; Safe 165 ms / >250 ms 53 vs 133 ms / 16 with today's set |
| 136 | Frame generation 3x (interpolation) played | not for this laptop | player: looks weird, no gain felt; it holds the real frame back (~60 ms more lag) |
| 137 | `VICTORY_VI_FRAMEGEN_MODE=predict` (new: frames predicted past the newest, nothing held back, no added lag) | opt-in, not usable here | at a 1920x1080 window the motion search and the extra frames took the GPU to 92 %: real fps 8 -> 2.7, warped edges. Frame generation needs a real base of ~20 fps and GPU room this laptop does not have |
| 138 | Window title and stats box show the frames shown with frame generation (real + generated) | added | "8 fps (24 shown with frame generation)" |
| 139 | `VICTORY_ASK_FIRST=1` (foxhound: write-watch asked on a thread of its own while settles run), `VICTORY_WINDOW_TAILS=1`, `VICTORY_WINDOW_UPLOAD=1` + `VICTORY_CARD_WINDOWS_MB=512` | opt-in, not adopted | walking 145 / 140 / 144 ms vs 127; >250 ms 75 / 49 / 63 vs 10; ASK_FIRST 12 freezes over 0.9 s |
| 140 | `VICTORY_MEMORY_RECENT_FRAMES=N` (only title-memory windows named in the last N frames refreshed) and `VICTORY_ALIAS_STALE=1` (Steenax6: settle when a refresh's physical page was written through another address) | opt-in, not measured yet | code in; default off |
| 141 | Pre-build shaders fixed: `translate --pipelines` kept nothing, and `translate --warm all` keyed its translations without the device's facts (wave 32, view heap limit), so a run never found them | fixed | warm-up now makes the device first; 25,683 shaders in 342 s on 10 threads (0.81 GB); 5 min of play on that cache: 1,611 shader uses, 2 translated anew |
| 142 | `VICTORY_WIDE_REFRESH=1` / `VICTORY_PARALLEL_REFRESH=1` / both, on today's set (helper threads were 95 % idle) | not adopted | first batch 140 / 132 / 138 ms vs 139; repeat in reverse order PR 139 vs 124: the first run of each batch is ~15 ms slower, no gain left |
| 143 | Release build (no `diagnostics` feature) vs the diag build players ran | adopted (launcher 1.3.9) | walking 120 / 126 ms vs 133 / 141 (ABBA order); the diag timers read the clock ~7 ms a frame on the submitting thread; release has no long-frame lines |
| 144 | DirectX 12 Agility SDK 1.620 (runtime in `D3D12\` beside the engine, device through `ID3D12SDKConfiguration1::CreateDeviceFactory`) | Windows 10 fix | Windows 10's runtime refused root signatures with flags 0xc00 (heap-indexed views and samplers): pipelines missing, the title stopped at frame 72 (RTX 5070, 22H2); with the runtime nothing is refused |
| 145 | Agility through exported `D3D12SDKVersion` (first try, launcher 1.4.0) | replaced | with the export and no file, every device of the process failed (0x887E0003, also on Windows 11); the device factory falls back to Windows' own runtime |
| 146 | `VICTORY_MEMORY_RECENT_FRAMES=30` / `=120` (only title-memory windows named lately refreshed) | opt-in, not adopted | walking 130 / 126 ms vs 126 (release + frame log); >250 ms 28 / 14 vs 24 |
| 147 | `VICTORY_FRAME_LOG=1` in release builds (long-frame lines for reports) | adopted (launcher 1.4.5) | 126 ms walking with it, as without |
| 148 | Ports from other forks: game files opened sharing writes (cold-project-vi 670b53d), page-mapping lock in turn `VICTORY_MAP_FAIR` (AntoninMichelq 4d6eead), texture read-back buffer pool `VICTORY_READBACK_POOL` (trustno1 f9eaf5e idea), heap-pass spans from the copies' own slot spans | adopted | see TRICKS 149 for the walking test |
| 149 | The TRICKS 148 build vs the one before (release, frame log), new / old / new | adopted | walking 118 / 133 / 118 ms; >250 ms 1 / 26 / 0; worst 290 / 629 / 204 ms; read-back buffers reused 8,192, made 41 |
| 150 | The 206 shaders that do not translate (195 GS_VoxelizeGeneric: an address from a hardware SGPR, `s9 & 0xff` as high bits; 10 PS_PedTexturedCutOutTint_Zero: POPS, primitive-ordered pixel shading; 1 shadow ray trace: a lane mask as data) | not translated | none used in 158 test runs ("shader does not translate" never logged); would need the console's NGG GS system pointer and an ROV form of POPS |
| 151 | Heap pass: unchanged slots left in place (`Picked::keep`), root view slot maps on the fast hash; black shore fix (mesh records one-dimensional, Xeltax/VIcky 456c910) | adopted | profile walk6: bind 88 ms summed over recording threads, forget+keep 14.6, SipHash 5; walking new / old / new 120 / 120 / 113 ms (card ~95 % busy on this laptop: GPU-bound now), slot loop 31 -> 28 ms |
| 152 | 960x540 output on the current build (the laptop is GPU-bound now) | not adopted | walking 116 / 119 ms vs 117 / 131 at 1280x720: most card work does not follow the output size |
| 153 | `VICTORY_SPANS_QUICK` (AntoninMichelq 153d6d8: a write of no placed texture view leaves the heap's spans lock alone unless the slot may be in it) | adopted, on | neutral here (GPU-bound): walking 113 / 116 / 119 ms new / old / new, submit thread the same; the fork measured the submitting thread's wait 3.4 -> 2.6 ms a frame |
| 154 | Render scale 0.35 (below the 0.5 everything runs at) | dropped | the title did not take it (no patch line), walking 139 / 131 ms vs 117 |
| 155 | Drop mips 3 instead of 2 on the GPU-bound laptop | not adopted | walking 116 / 116 ms vs 118 (noise); card memory 3.7 vs 4.0 GB |
| 156 | Turning test, tonight's build (rel5) vs yesterday's (rel2), both orders | stable | new / old 134 / 115 ms, then old / new 130 / 119: the first run of a pair is the slow one; no crash, no frame over 250 ms in any |
| 157 | `VICTORY_MESH_ONE_DIM=0` | added | the black shore fix can be turned off (mesh records keep y and z, cut to one) |
| 158 | `VICTORY_HEAP_PASS_THREADS=6` vs 4 on the current build | no gain | heap pass slot loop 26.1 vs 27.0 ms (the rest of the pass is in slot order); 4 stays |
| 159 | `VICTORY_PRESENTS_AHEAD=2` instead of 3 | adopted (launcher 1.4.7) | walking 119 vs 118 ms (2 ran first, the slow slot of a pair); one frame less queued, so input shows a frame sooner |
| 160 | `VICTORY_SYNC_THREADS=4` (new, default): the view-heap pass makes the slots of changed records on 4 threads, gathered over the heap's changed pages | adopted | ABBA walking 117.8 / 116.7 ms vs 119.7 / 120.9 with `=1`; the slot step 10.2 vs 11.2 ms a frame (most passes stay under the 512-record mark) |
| 161 | Fork ports: refresh with nothing written returns at once (Steenax6 6c167e8a), a submission's pending refreshes hashed by one multiply (Steenax6 d478e027, in part), the title's int3 at +0x4dcbc9d a nop (AntoninMichelq 77697405, Windows 10 0x80000003), the title's 30 s watchdog told to quit (KyleS98 b686df10 / trustno1 aee4c45a), `VICTORY_GPU_TIMING=0` no longer turns the late wait off (CatChow0 c12bdb9c) | adopted | in the runs of 160: both patches found and applied, no crash |
| 162 | GPU state while walking (nvidia-smi dmon) | measured | 99 % busy at 1,840-1,940 MHz (top boost), 42-47 W of a 50 W limit, memory controller ~10 %, PCIe 0.5-3 GB/s: shader-bound, not power-, bandwidth- or paging-bound |
| 163 | Skipped ports: Biskwit `PAGE_MAP_ASIDE` (remapping ~1 ms on walking frames, one 150 ms frame), AntoninMichelq `TEXTURE_STALE_MS` (our sweep already lets idle textures go after 1 s over budget), Steenax6 shader fixes (would change every cached shader) | skipped | |
| 164 | `VICTORY_LAZY_COMPARE_MB=64` (Hardrocksnail e931f0b3 / trustno1 f7cc776de: big card copies compared only where written lately, before a send and in a sweep) | ported, off by default | ABBA walking 118.4 / 128.3 ms with it vs 121.0 / 117.4 without; the card compared ~65 % fewer pieces (49,000 vs 90,000 left out per 5 s) but the frame did not follow |
| 165 | Session reports through a relay on the home server (`launcher/relay/relay.py`, behind a Cloudflare tunnel; the Discord webhook only in the server's env file) | adopted (launcher 1.4.8) | a public webhook in the launcher was deleted by Discord; Cloudflare turns away requests without a User-Agent (403), so the launcher sends one |
| 166 | Resizable BAR (on, BAR1 4 GB): `VICTORY_WINDOW_UPLOAD=1` + `VICTORY_CARD_WINDOWS_MB=192` | not adopted | walking 119.7 vs 114.3 ms (and the normal run had the slow first slot); 49 windows (160 MB) on the card, the card's own memory 4,181 vs 3,769 MB of a 3,367 MB budget: on a 4 GB card the room costs more than the copies save. Untested on 8 GB+ cards |
| 167 | Player reports via the relay (1 Dec): RX 6600 8 GB + 16 GB RAM, Auto (1080p, drop mips 1, 3 GB budget) 1.4-2.5 fps with ~2,000-3,400 host texture copies and ~1,750 fresh staging buffers per frame (pool off in the launcher), VRAM 6.4 of 7.2 GB, 2.4 GB RAM free; Custom 960x540 drop 4 = ~10 fps. Ryzen 3 7320U iGPU 7 GB RAM: out of memory (0x8007000E) before the world | launcher 1.5.0 | Auto: drop mips 1 only for 12 GB+ cards with 24 GB+ RAM, budget at most 2 GB under 24 GB RAM, staging pool on at 24 GB+ RAM, iGPU (0 MB) gets the lightest set, RAM under 12 GB said on the Play page |
| 168 | Texture upload pass capped at 20 ms instead of 180 (`VICTORY_TEXTURE_STAGE_MS`; ReZOn e2bf3ae3 caps it at 6-40 ms) | inconclusive | turning test 173.5 / 125.4 ms with 20 vs 164.0 / 174.3 with 180; every run of the evening was 10-50 ms slower than the morning's (Windows Search indexing), so not changed |
| 169 | The game's own upscaler (`VICTORY_UPSCALER=6`) with a smaller scene, as Neo / trustno1 get with DLSS | already in | `victory-game` makes the upscaler picker return 6 in every run (FSR 4 draws black here), so the launcher's `VICTORY_RENDER_SCALE=0.5` already halves the scene; the switch's own patch then finds `mov eax,6; ret` and says Differs (logged with the bytes found from now). Neo's and trustno1's DLSS gains come from 720p FSR 4 / DLSS scenes: here DLSS would only buy picture quality |
| 170 | PC key layout + mouse look (raw input, F5) and native PlayStation pads (DS4, DualSense, Edge; USB/Bluetooth; rumble), from KyleS98/VIctory-Neo; `VICTORY_TEXTURE_MAX` texel cap (Neo, after caiocpl); guard-lock spin `VICTORY_GUARD_SPIN_US` (iMxAndyy) | pushed for friends' testing (launcher 1.5.2) | builds, clippy clean, 128 input tests incl. PlayStation report parsing and CRC; walk test of the build 130 ms (evening runs 127-171), 1 stutter; not played by hand on this laptop |
| 171 | Outdoors (a player's save on the deck at night; the indoor walk no longer shows the card's limit), diag build, 12 min each: drop mips 2 + 1536 MB 195 ms, 56 >250 ms, card 4.47/3.37 GB; `TEXTURE_MAX=512` + drop 0 156 ms; + `CARD_ROOM_FOR_TARGETS_MB=1400` 155 ms (one 7.8 s stall); + Dathinel light 0.8/1.5 188 ms; cap 512 + budget 1024 146 ms, 43, 3.97 GB; + `CARD_BUFFERS_MB=256` 253 ms, 122 (copies read over the bus); + `AMBIENT_MARCH=3` 148 ms | adopted (launcher 1.5.7): cap 512 + budget 1024 on 4 GB, cap 1024 on 6-11 GB, MARCH=3, heat haze (731a39171b568298) skipped | outdoors 195 -> 146 ms; the user's game had crashed going outside (device removed at 4.6/3.4 GB) |

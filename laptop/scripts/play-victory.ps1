# Starts your copy of the title under VIctory (the fxceless fork plus fixes from other forks,
# built from branch good-G13 in C:\vi\victory-good). Offline by design.
#
# Controls: Xbox controller, and/or keyboard and mouse played like a PC game (fxceless PR #577):
# mouse look, the series' usual PC keys, F switches to the vehicle layout. Esc or Alt-Tab frees
# the mouse, a click captures it again. Rebind in victory.toml under [controls].
#
# Saves (incl. the terms you accepted): C:\vi\victory-data
# Shader/pipeline cache (pre-built, ~4 GB): C:\vi\victory-cache
# Each run's log: C:\vi\runs\victory-<date-time>-<quality>\log.txt
#
#   -Quality Low    (default) the game is told it is on a 720p TV; texture copies capped at 1 GB
#   -Quality Medium a 1080p TV, otherwise as Low
#   -Quality Full   VIctory's defaults (4K TV, no texture cap) - runs out of memory on this laptop
#   (default)       Series S profile: the game renders 1280x720, stretched to 1080p (fxceless PR #188).
#                   Run W: 2.9-3.0 fps in the world, 7.7 GB peak, 12 min stable.
#   -SeriesX        Series X profile (4K): sharper but 1.6 fps and 10.3 GB peak (run R)
#   -FullRes        the game renders at its full internal resolution (sharper; G13 2.64-2.71 fps)
#   -Sharp          full resolution and a 2 GB texture budget: the sharpest picture with the most
#                   textures loaded (run G13a: 2.49 fps, 66 textures waiting vs ~200 at 1 GB)
#   -Fast           "BEAST": Dathinel/victory-4gb main + fxceless main + our fixes (branch dath-test,
#                   build victory-build-dath9 = branch dath-opt: dath-test + mip drop + texture keep + fxceless #1234, #1066, masked patch, #1274) with the settings the overnight test of 2026-11-27 kept,
#                   one at a time (runs\overnight-results.txt): 6.21 and 6.22 fps in two 12-minute runs
#                   (G19: 3.06-3.15), frames 152-185 ms, ~160-570 textures waiting, faces drawn,
#                   water volumetrics built, no haze; watchdog pause, pool fix and water copy-back in.
#   -Fast -LowVRAM 960x540 output, half-scale rendering, mip drop 4 and a 1280 MiB texture budget.
#   -Release       With -Fast -LowVRAM, use the release executable and a separate shader cache.
#   -TexturePool   With -Fast, reuse up to 48 MiB of idle texture staging buffers.
[CmdletBinding()]
param(
  [ValidateSet('Low', 'Medium', 'Full')][string]$Quality = 'Low',
  [switch]$SeriesX, [switch]$FullRes, [switch]$Sharp, [switch]$Fast, [switch]$Lowest,
  [switch]$LowVRAM, [switch]$Release, [switch]$TexturePool,
  [switch]$ResidentMips, [switch]$CopyBatch, [switch]$TraceUploadOverlaps, [switch]$Report, [string]$Symptom, [switch]$SmallTextures, [ValidateSet(0,1,2)][int]$Residency = 0, [ValidateRange(0.0,1.0)][double]$Sharpen = 0, [ValidateRange(0.0,0.2)][double]$Dehaze = 0, [switch]$AmbientSettle, [switch]$UploadGuard, [switch]$NoTricks, [switch]$NoFrameGen, [switch]$FrameGen, [ValidateRange(2,10)][int]$FrameGenX = 2,
  [string]$Game = 'D:\Games\xbox-dump\game_scarlett_master.exe',
  [string]$FastBuildDir = 'C:\vi\victory-build-skin',
  [string]$SaveSource = 'C:\vi\victory-data',
  [string]$FastData = 'C:\vi\victory-data-dath',
  [string]$DiagCache = 'C:\vi\victory-cache-skin',
  [string]$ReleaseCache = 'C:\vi\victory-cache-dath-release',
  [string]$RunsDir = 'C:\vi\runs',
  [string]$WorkDir = (Join-Path $PSScriptRoot '..\..')
)
if (($ResidentMips -or $CopyBatch -or $TraceUploadOverlaps) -and (!$Fast -or $Release)) {
  throw '-ResidentMips, -CopyBatch, and -TraceUploadOverlaps require diagnostic -Fast.'
}
if ($Report) {
  & (Join-Path $PSScriptRoot 'new-session-report.ps1') -RunsDir $RunsDir -Symptom $Symptom
  return
}
if (($LowVRAM -or $TexturePool) -and !$Fast) { throw '-LowVRAM and -TexturePool require -Fast.' }
if ($Release -and (!$Fast -or !$LowVRAM)) { throw '-Release requires -Fast -LowVRAM.' }
if ($Fast) {
  $smallOutput = $Lowest -or $LowVRAM
  $profile = if ($Release) { 'release' } else { 'diag' }
  $exe = Join-Path $FastBuildDir "$profile\victory.exe"
  $cache = if ($Release) { $ReleaseCache } else { $DiagCache }
  foreach ($path in @($exe, $Game)) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "File not found: $path" }
  }
  $exe = (Resolve-Path -LiteralPath $exe).Path
  $Game = (Resolve-Path -LiteralPath $Game).Path
  if (!(Test-Path -LiteralPath $FastData) -and (Test-Path -LiteralPath $SaveSource -PathType Container)) {
    Copy-Item -LiteralPath $SaveSource -Destination $FastData -Recurse -ErrorAction Stop
  }
  $run = Join-Path $RunsDir "victory-$(Get-Date -Format 'yyyyMMdd-HHmmss')-Fast"
  New-Item -ItemType Directory -Force $run -ErrorAction Stop | Out-Null
  Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  $s = @{
    VICTORY_LEVELS_ON_DEMAND = '1'; VICTORY_ASYNC_SUBMIT = '1'; VICTORY_QUEUE2 = '1'; VICTORY_INDIRECT_WINDOW = '1'
    VICTORY_TEXTURE_NO_WAIT = '1'; VICTORY_MERGE_GAP = '64'; VICTORY_MERGE_RUNS = '4096'; VICTORY_STAGING_POOL = '0'
    VICTORY_COPY_PLAIN = '1'; VICTORY_JOIN_PARTS = '1'; VICTORY_BACK_OWN_VIEW = '1'; VICTORY_INDIRECT_GATHER = '1'
    VICTORY_CARD_REHASH_RUNS = '1'; VICTORY_TEXTURE_BUDGET_MB = $(if ($LowVRAM) { '1280' } else { '1536' })
    VICTORY_BLEND_INT_OFF = '1'; VICTORY_BVH_NO_HIT = '1'; VICTORY_WAVE_LDS_LOOSE = '0'
    VICTORY_AMBIENT = '1.2'; VICTORY_AMBIENT_AIR = '1.0'; VICTORY_PIPELINE_WAIT_MS = '10000'; VICTORY_BAKE_SOURCES = 'full'
    VICTORY_RENDER_SCALE = '0.5'; VICTORY_DISPLAY_MODE = $(if ($smallOutput) { '960x540' } else { '1280x720' })   # -Lowest: LOW1 6.45 vs 6.20 fps
    # what the ocean height map's shaders write copied back to the game: boats float
    VICTORY_TEXTURE_BACK = '1'
    # the game's hang watchdog paused, two object pools enlarged (byte-checked; ported from the G line)
    VICTORY_HOLD = '71B6330:1'; VICTORY_PATCH = '5AD8E60:E8DB605FFF:B800000100,5ABB240:E8FB3C61FF:B800000100'
    VICTORY_SKIP_PIPELINES = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\..\scripts\rt_off_hashes.txt') -Raw -ErrorAction Stop).Trim() + ',6f225b641c5b0708,5dc3b25986622949'   # VOL1 27 Nov: volumetrics off, 5.50 -> 6.25 fps
    # part of the shader cache key (the cache was pre-built with these exact values)
    VICTORY_NAN_SCRUB = '1'; VICTORY_WIDE_MERGE = '1'; VICTORY_TEXTURE_DROP_MIPS = $(if ($smallOutput) { '4' } else { '2' })   # DROP2: textures fit, rooms lit; -Lowest: DROP4 (6.38 fps, card -200 MB, blurrier)
    VICTORY_WAVE_WIDE_ONLY = '369cbe906ea72764,2cc4c197ee29e291,6f225b641c5b0708,2da4beb386509b77,02384a60fda6f2d0'
    # kept by the overnight test, in order
    VICTORY_WINDOW_REUSE = '1'; VICTORY_HEAP_LOCKS = '1'; VICTORY_HEAP_WORKER = '1'; VICTORY_LOOKUP_CACHE = '1'
    VICTORY_ABSENT_ONCE = '1'; VICTORY_ABSENT_MS = '1000'; VICTORY_FILLS_PLAIN = '1'; VICTORY_CARD_CHANGED_LIST = '1'
    VICTORY_VIEW_KNOWN = '1'; VICTORY_DIRTY_4K = '1'; VICTORY_UNWATCHED_FRAMES = '2'
    VICTORY_TEXTURE_ROOM_PERCENT = '94'; VICTORY_TEXTURE_CATCHUP = '1'; VICTORY_TEXTURE_STAGE_MS = '180'
    VICTORY_HEAP_PASS_MARKED = '1'
    VICTORY_CACHE_DIR = [IO.Path]::GetFullPath($cache); VICTORY_DATA_DIR = [IO.Path]::GetFullPath($FastData); VICTORY_LOG = 'info'; NO_COLOR = '1'
  }
  if ($TexturePool) {
    $s.VICTORY_STAGING_POOL = '1'
    $s.VICTORY_STAGING_POOL_MB = '48'
  }
  if ($ResidentMips) { $s.VICTORY_RESIDENT_MIP_RANGE = '1' }
  if ($CopyBatch) { $s.VICTORY_CARD_SYNC_BATCH = '1' }
  if ($TraceUploadOverlaps) { $s.VICTORY_TRACE_UPLOAD_OVERLAPS = '1' }
  # 29 Nov default set (batches 2-4: no textures shown empty, 300 MB less VRAM, best fps 4.99-5.07):
  # small textures 4 KiB-placed, upload guard, room light by the clock, CAS 0.5, black point 0.03.
  # -NoTricks: the earlier preset.
  if (!$NoTricks) {
    $SmallTextures = $true; $UploadGuard = $true; $AmbientSettle = $true
    # reads ahead of flights stay on: title buffer copies of GPU results take the frame before's
    # instead of waiting (batch 9: settles 115.7 -> 0 ms, 230 -> 138 ms a frame)
    $s.VICTORY_FILL_AHEAD_KEEP = '1'
    # our card passes batched, hashed over the title buffer's bytes only, a group a piece
    # (batch 11: send-and-hash + compare 22 -> 5-7 ms of the card a frame, GPU 87 -> 74 %)
    $s.VICTORY_CARD_SYNC_BATCH = '1'; $s.VICTORY_CARD_HASH_LEN = '1'; $s.VICTORY_CARD_HASH_WIDE = '1'
    # streamed-out textures kept 8 s instead of 2 (walking test: stutters >250 ms 115 -> 26, worst 9.4 -> 0.42 s)
    $s.VICTORY_TEXTURE_KEEP_MS = '8000'
    # present on its own thread, our helper threads above normal (walking test 30 Nov: stutters >250 ms 37 -> 7-21)
    $s.VICTORY_ASYNC_PRESENT = '1'; $s.VICTORY_HELPER_PRIORITY = '1'
    # 30 Nov: presents with the interface plane go behind the queue too, up to 3 in the line: the title
    # goes on to its next frame instead of waiting ~92 ms for the submitting thread (walking: frames
    # 1,764-1,925 -> 1,983-2,069, 142-145 -> 131-138 ms, stutters unchanged). Async present did nothing before.
    $s.VICTORY_PRESENT_PLANES_BEHIND = '1'; $s.VICTORY_PRESENTS_AHEAD = '3'
    # list upload buffers reused instead of freed on the thread that lands flights (~20 ms a frame of driver
    # frees in the profile): walking frames 2,001 -> 2,088 on average, 127-133 ms, all reused, 0.2 MB idle
    $s.VICTORY_LIST_UPLOAD_POOL = '1'
    # the heap buffer pass makes its views on 4 threads (after the made lock was striped): slot loop 41 -> 29 ms
    # a pass, walking 2,178-2,262 -> 2,406 frames, 122 ms median
    $s.VICTORY_HEAP_PASS_THREADS = '4'
    # skin bakes upload 512 MB of their own textures first: black and red faces in cutscenes gone (64 left them)
    $s.VICTORY_BAKE_SOURCES_MB = '512'
    # adjacent title-memory copies joined: ~3% more frames walking
    $s.VICTORY_JOIN_COPIES = '1'
    # frame generation stays opt-in (-FrameGen): at about 7 real fps the frames between show their guesses
    # and input feels later (player, 29 Nov)
    if (!$PSBoundParameters.ContainsKey('Sharpen')) { $Sharpen = 0.5 }
    if (!$PSBoundParameters.ContainsKey('Dehaze')) { $Dehaze = 0.03 }
  }
  # 29 Nov opt-in tricks (see laptop/results/runs.md):
  # 4 KiB placement of small textures (same textures, less VRAM)
  if ($SmallTextures) { $s.VICTORY_SMALL_TEXTURES = '1' }
  # residency priorities: 1 = targets high, sampled textures low; 2 = targets high only
  if ($Residency) { $s.VICTORY_RESIDENCY = "$Residency" }
  # contrast-adaptive sharpening and a black point on the game image (not the HUD)
  if ($Sharpen -gt 0) { $s.VICTORY_SHARPEN = "$Sharpen" }
  if ($Dehaze -gt 0) { $s.VICTORY_DEHAZE = "$Dehaze" }
  # the room-light average follows the clock, not the frame count (fog cap no longer lags at 5 fps)
  if ($AmbientSettle) { $s.VICTORY_AMBIENT_SETTLE = '250,3' }
  # texture uploads re-checked at submission under a predicate (rainbow/confetti skin from a late upload over a bake)
  if ($UploadGuard) { $s.VICTORY_UPLOAD_GUARD = '1' }
  # frames generated between the game's own (cold-project-vi): smoother motion, +half a frame of lag,
  # costly on a 4 GB laptop at 1080p (GPU 111 -> 418 ms in one test)
  if ($FrameGen -or $PSBoundParameters.ContainsKey('FrameGenX')) { $s.VICTORY_VI_FRAMEGEN = '1'; $s.VICTORY_VI_FRAMEGEN_X = "$FrameGenX" }
  foreach ($k in $s.Keys) { Set-Item "Env:$k" $s[$k] }
  $argv = @('run', ('"{0}"' -f $Game), '--execute', '--console', 'series-s')
  $p = Start-Process -FilePath $exe -ArgumentList $argv -WorkingDirectory $WorkDir -NoNewWindow -PassThru -RedirectStandardError "$run\log.txt" -ErrorAction Stop
  # The game ahead of background apps for CPU time (AboveNormal, not High: High starves Windows' own input/audio)
  try { $p.PriorityClass = 'AboveNormal' } catch {}
  $p.WaitForExit()
  Write-Host "Run saved to $run"
  return
}
if ($Sharp) { $FullRes = $true }
# G19 = G13 + fxceless #1323: the game's own upscaler renders at half scale (run RS1, 2026-11-26:
# 2.93 fps vs G13's 2.64-2.71, card time 205 -> 68 ms a frame, 12 min stable; softer picture).
# Patches three places in the game's code only if build 1.0.2.1's bytes are exactly there.
if (-not $FullRes) { $env:VICTORY_RENDER_SCALE = '0.5' } else { Remove-Item Env:VICTORY_RENDER_SCALE -ErrorAction SilentlyContinue }
# Copies of memory Windows cannot watch are refreshed every second frame (sagouindupm/Mandy's setting):
# run RS2, half scale + this: 3.15 fps, 12 min stable (RS1 without it: 2.93; on G13 alone: 2.72, neutral)
$env:VICTORY_UNWATCHED_FRAMES = '2'

switch ($Quality) {
  'Low'    { $env:VICTORY_DISPLAY_MODE = '1280x720' }
  'Medium' { $env:VICTORY_DISPLAY_MODE = '1920x1080' }
  'Full'   { Remove-Item Env:VICTORY_DISPLAY_MODE -ErrorAction SilentlyContinue }
}
if ($Quality -ne 'Full') {
  # 2 GB: textures stay loaded instead of being dropped (run G10t, Series S, same speed as 1 GB);
  # 1536 ran out of memory in an early Series X test (run I)
  $env:VICTORY_TEXTURE_BUDGET_MB = '1024'   # G13: 1 GB is faster (run G13b 2.80 fps; 2 GB: 2.49)
  # with half scale the card has room: 2 GB loads about half the waiting textures at the same speed
  # (run RS3 3.06 fps, 104 waiting; RS2 at 1 GB 3.15 fps, 195 waiting)
  $env:VICTORY_TEXTURE_BUDGET_MB = '2048'
}
# Settings measured best on this laptop (RTX 3050 4 GB, 16 GB RAM) on 2026-11-25:
# 12 min in the world without a crash, ~5,000 draws/frame, 1.6 fps, 10.3 GB peak (runs C, E, G, N).
$env:VICTORY_LATE_WAIT = '3'          # send work ahead of the wait for the card
$env:VICTORY_TEXTURE_NO_WAIT = '1'    # textures read in place, not behind remaps
$env:VICTORY_PIPELINE_WAIT_MS = '24'  # a frame waits at most 24 ms for a pipeline
$env:VICTORY_LEAN_WINDOWS = '1'       # fxceless PR #265: title memory windows on the card, no CPU copy
# The two lighting passes NVIDIA refuses as 64-lane programs run in the wave-wide form (vx-layer),
# with their shared memory ordered exactly (fxceless PR #500): rooms and characters get lit.
#  + the two water volumetrics computes (fxceless PR #695), refused the same way (run R: built, 1.65 fps)
$env:VICTORY_WAVE_WIDE_ONLY = '369cbe906ea72764,2cc4c197ee29e291,5dc3b25986622949,6f225b641c5b0708'
$env:VICTORY_JOIN_COPIES = '1'        # fxceless PR #705: adjacent title-memory copies joined (fewer kernel calls)
$env:VICTORY_LDS_EXACT = '1'
$env:VICTORY_TEXTURE_HOT = '1'        # vx-layer: no flicker from textures rewritten through another mapping
# G10 (run G10n, 2026-11-25 evening: 2.49 fps vs G9's 2.27, 12 min, no crash, 7.8 GB peak):
$env:VICTORY_WIDE_REFRESH = '1'       # copies of title memory brought up to date on several threads
$env:VICTORY_WIDE_MERGE = '1'         # what the GPU wrote merged back on several threads
$env:VICTORY_WIDE_BACK = '1'
$env:VICTORY_CARD_REHASH_RUNS = '1'
$env:VICTORY_NARROW_WAITS = '1'       # ztrx #139: enhanced barriers around indirect-argument clamps
# CPU and GPU overlap: copy-back of a frame while the card draws the next (run G10r1: 2.78 fps,
# 12 min, no crash; G10n without it 2.49)
$env:VICTORY_RELAY = '1'
$env:VICTORY_RT_MISS = '1'            # rays miss (no ray-tracing structures here): lit faces, no speckle
$env:VICTORY_HOLD = '71B6330:1'       # the game's hang watchdog paused (frames take seconds here)
# two of the game's object pools enlarged in memory (it stopped after 7-8 min in cutscenes); only
# applied if the code there is exactly what is expected (title build 1.0.2.1)
$env:VICTORY_PATCH = '5AD8E60:E8DB605FFF:B800000100,5ABB240:E8FB3C61FF:B800000100'
# G10's own cache (pre-built for these settings; RT_MISS, WAVE_WIDE_ONLY and LDS_EXACT are part of its key)
$env:VICTORY_CACHE_DIR = 'C:\vi\victory-cache-g12'
# Saves in a folder Claude's test runs can read too; the first time, copied from AppData.
$data = 'C:\vi\victory-data'
if (-not (Test-Path $data) -and (Test-Path "$env:LOCALAPPDATA\victory\data")) {
  Copy-Item "$env:LOCALAPPDATA\victory\data" $data -Recurse
  Write-Host "Copied your VIctory saves to $data"
}
$env:VICTORY_DATA_DIR = $data
$console = if ($SeriesX) { @('--console', 'series-x') } else { @('--console', 'series-s') }

$run = "C:\vi\runs\victory-$(Get-Date -Format 'yyyyMMdd-HHmmss')-$Quality$(if ($SeriesX) { '-X' } else { '-S' })"
New-Item -ItemType Directory -Force $run | Out-Null
Set-Location 'C:\vi\victory'   # victory.toml (the game's path) is read from here
$env:NO_COLOR = '1'
$argv = @('run', ('"{0}"' -f $Game), '--execute') + $console
# The newest build that tested good (run P, branch good-G3: G2 + remap fix #606, #615, and
# VICTORY_TEXTURE_DROP_MIPS from #610, off here). Earlier good builds, newest first:
# C:\vi\victory-build-g2\release\victory.exe (run N)
# C:\vi\victory-build-good\release\victory.exe (run G)
# Run W, branch good-G8 = G3 + fxceless PR #188 (Series S second plane + plain stretch):
# C:\vi\victory-build-g8\release\victory.exe
# Now: branch good-G9 = G8 + Belobug's ambient light (shadows lit instead of black; VICTORY_AMBIENT=off
# turns it off, 0.4 dimmer, 0.8 brighter). Same speed as G8 (runs X-G8-control, X-G9-ambient).
# G9 (with cache C:\vi\victory-cache): C:\vi\victory-build-g9\release\victory.exe
# Now: branch good-G10 (worktree C:\vi\victory-g10) = G9 + fxceless #854 (wave64 paired on
# NVIDIA, ~230 more shaders), #911, #936, #916, #823, ztrx #135/#139/#144, mesh mask, shaded ambient
# (Belobug cd9f78c), thin LTO, VICTORY_RT_MISS/HOLD/PATCH (victory-xbox-build-v6).
# G10: C:\vi\victory-build-g10\release\victory.exe (cache victory-cache-g10, 2 GB textures)
# Now: G13 = G10 + klbf water copy-back (boats float), Yeetbot #71 (10 more shaders), fxceless #1044,
# #1066, #1068, fast cores, Dathinel's texture floor, Pavl3000's heap-walk skip and prefetch.
# Run G13b: 2.80 fps, 7.4 GB peak, 12 min stable. Cache: victory-cache-g12.
Start-Process -FilePath 'C:\vi\victory-build-g19\release\victory.exe' -ArgumentList $argv -NoNewWindow -Wait -RedirectStandardError "$run\log.txt"
Write-Host "Run saved to $run"

# What the launcher knows about VIctory's switches: the measured base set, the presets, and a catalog with
# plain descriptions for the Advanced page. Every number in a description comes from laptop/docs/TRICKS.md.

$script:Presets = [ordered]@{
  'Auto'     = 'Picks the settings from your graphics card memory, CPU threads and RAM (on a 4 GB card it is Fast).'
  'Fast'     = 'Recommended. Every change that measured faster on a 4 GB laptop, 720p output.'
  'Low VRAM' = '960x540 output, blurrier textures (mip drop 4), 1280 MB texture budget. For 4 GB cards that run out.'
  'Quality'  = '1080p output, same speed settings as Fast. Sharper, a little slower.'
  'Safe'     = 'Fast without the newest frame and thread changes. Try this if you see flicker or crashes.'
  'Custom'   = 'Your own settings from the Graphics, Performance and Advanced pages.'
}

function New-DefaultConfig {
  [ordered]@{
    version     = 1
    paths       = [ordered]@{ game = ''; engine = ''; source = ''; data = ''; cache = ''; logs = (Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\logs') }
    preset      = 'Auto'
    graphics    = [ordered]@{ console = 'series-s'; output = '1280x720'; sharpen = 0.5; dehaze = 0.03; frameGen = $false; frameGenX = 2;
                              dropMips = 2; textureMax = 0; textureBudgetMB = 1536; textureKeepS = 8; maxAniso = 0; overlay = 'full' }
    performance = [ordered]@{ presentsBehind = $true; presentsAhead = 2; heapPassThreads = 4; listUploadPool = $true; asyncPresent = $true;
                              helperPriority = $true; fillAheadKeep = $true; cardSyncBatch = $true; smallTextures = $true; uploadGuard = $true;
                              ambientSettle = $true; bakeSourcesMB = 512; processPriority = 'AboveNormal'; stagingPool = $false }
    advanced    = [ordered]@{ logLevel = 'info'; overrides = [ordered]@{} }
    updates     = [ordered]@{ autoCheck = $true; autoInstallLauncher = $true; repo = 'real69xaros/victory-lowend-guide'; branch = 'main'; lastChecked = ''; profile = 'release'; releaseMoved = $false
                              autoInstallEngine = $true; engineRelease = ''; autoBuildEngine = $true; autoPrebuild = $true }
    ui          = [ordered]@{ minimizeOnPlay = $false; keepSessions = 30; lastSeenVersion = ''
                              # After each play: a report (PC, settings, fps, the log's last lines; no user name, no
                              # paths of yours) to the developer's Discord channel, to find what to optimize next.
                              sendReports = $true; reportNoticeShown = $false; reportId = ''; pendingSince = '' }
    # Reports go to a relay (a Cloudflare Worker, launcher/relay) that holds the Discord webhook as its secret:
    # a webhook in public code is deleted by Discord and open to anyone. Empty: not set up, reports wait (2 days).
    reports     = [ordered]@{ relay = 'https://reports.xis-hosting.com/report' }
  }
}

# What the PC has, read once: the largest graphics card's own memory (the registry's 64-bit size; WMI's
# AdapterRAM stops at 4 GB), its name, CPU threads and RAM.
function Get-HardwareInfo {
  if ($script:Hardware) { return $script:Hardware }
  $h = [ordered]@{ GpuName = 'unknown'; VramMB = 0; Threads = [Environment]::ProcessorCount; RamGB = 0 }
  try {
    $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in Get-ChildItem $class -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' }) {
      $props = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
      $bytes = $props.'HardwareInformation.qwMemorySize'
      if (-not $bytes) { $bytes = $props.'HardwareInformation.MemorySize' }
      if ($bytes -is [byte[]]) { $bytes = if ($bytes.Length -ge 8) { [BitConverter]::ToUInt64($bytes, 0) } else { [BitConverter]::ToUInt32($bytes, 0) } }
      if (-not $bytes) { continue }
      $mb = [int]([double]$bytes / 1MB)
      if ($mb -gt $h.VramMB) { $h.VramMB = $mb; $h.GpuName = "$($props.DriverDesc)" }
    }
  } catch {}
  try { $h.RamGB = [int][Math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) } catch {}
  $script:Hardware = $h
  $h
}

# The Auto preset: Fast's measured speed set, scaled to the PC. Only a 4 GB RTX 3050 laptop with 12 threads was
# measured; larger cards get more of the GPU's own work (sharper output, more filtering) and
# stronger CPUs more threads on the per-frame heap pass. The internal render scale stays at 0.5 (0.75 and 1.0
# stop the game).
function Set-AutoSettings($cfg) {
  $hw = Get-HardwareInfo
  $g = $cfg.graphics; $p = $cfg.performance
  $v = $hw.VramMB
  $ram = $hw.RamGB
  if ($v -lt 3500)               { $g.output = '960x540'; $g.dropMips = 4; $g.textureBudgetMB = 1024 }   # 2-3 GB cards, integrated graphics (0)
  elseif ($v -lt 5500)           { }                                                                       # 4 GB: Fast as measured
  elseif ($v -lt 7500)           { $g.output = '1600x900'; $g.textureBudgetMB = 2048; $g.maxAniso = 4 }
  elseif ($v -lt 11500)          { $g.output = '1920x1080'; $g.textureBudgetMB = 3072; $g.maxAniso = 8 }
  else                           { $g.output = '1920x1080'; $g.textureBudgetMB = 6144; $g.maxAniso = 16; $g.textureKeepS = 20
                                   if ($ram -ge 24) { $g.dropMips = 1 } }
  # Textures: the cap (VICTORY_TEXTURE_MAX, graphics.textureMax) is off again in 1.5.8: the picture looked darker and
  # coarser in play (1 Dec); kept as a choice until a same-view comparison clears it. Its measurements:
  # a cap on the longest side (VICTORY_TEXTURE_MAX) in place of dropping the same levels of every
  # texture (drop mips 2 showed a 512 texture at 128). Outdoors on the RTX 3050 4 GB laptop (1 Dec, a player's
  # save): drop mips 2 and 1.5 GB 195 ms a frame, 56 frames over 250 ms, card 4.47 of 3.37 GB; cap 512 and
  # 1 GB 146 ms, 43, 3.97 GB. Neo measured cap 1024 on an RX 6600 8 GB: 14.6 -> 17.3 fps, no more 3-10 s stalls.
  # Textures are prepared on the CPU before the card gets them. One level more detail (drop 1) took a 12 GB
  # RTX 4070 SUPER with 48 GB RAM from 9.7 to ~12 fps (30 Nov), but an 8 GB RX 6600 with 16 GB RAM ran Auto
  # (drop 1, 1080p, 3 GB budget) at 1.4-2.5 fps, creating ~2,000 texture copies and upload buffers every frame,
  # and ~10 fps at drop 4 (player reports, 1 Dec). Drop 1 only for 12 GB+ cards with 24 GB+ RAM; drop 2 (the
  # measured Fast default) otherwise.
  $t = $hw.Threads
  $p.heapPassThreads = if ($t -le 6) { 1 } elseif ($t -le 8) { 2 } elseif ($t -le 16) { 4 } else { 6 }
  if ($t -le 6) { $p.presentsAhead = 1 }
  # Under 16 GB of RAM: the game alone keeps 6-7 GB resident, so textures leave sooner and bakes upload less.
  if ($hw.RamGB -gt 0 -and $hw.RamGB -lt 15) { $g.textureKeepS = [Math]::Min([int]$g.textureKeepS, 4); $p.bakeSourcesMB = 256 }
  # Under 24 GB RAM: at most 2 GB of textures (the RX 6600 above had 2.4 GB of its 16 GB free at a 3 GB budget).
  if ($hw.RamGB -gt 0 -and $hw.RamGB -lt 24) { $g.textureBudgetMB = [Math]::Min([int]$g.textureBudgetMB, 2048) }
  # 24 GB+ RAM: texture upload buffers are kept and used again (fewer long frames while textures stream in,
  # about 0.5 GB more PC memory; laptop TRICKS 14).
  $p.stagingPool = ($hw.RamGB -ge 24)
}

# One line on what Auto found, for the Play page.
function Get-AutoSummary {
  $hw = Get-HardwareInfo
  'Auto found: {0}, {1:N0} GB video memory, {2} threads, {3} GB RAM.' -f $hw.GpuName, ($hw.VramMB / 1024), $hw.Threads, $hw.RamGB
}

# Applies a preset to a config (graphics + performance). 'Custom' leaves it as it is.
function Set-Preset($cfg, [string]$name) {
  $d = New-DefaultConfig
  if ($cfg.graphics -and $cfg.graphics.overlay) { $d.graphics.overlay = $cfg.graphics.overlay }   # a taste, not a speed setting: kept
  switch ($name) {
    'Auto'     { $cfg.graphics = $d.graphics; $cfg.performance = $d.performance; Set-AutoSettings $cfg }
    'Fast'     { $cfg.graphics = $d.graphics; $cfg.performance = $d.performance }
    'Low VRAM' { $cfg.graphics = $d.graphics; $cfg.performance = $d.performance
                 $cfg.graphics.output = '960x540'; $cfg.graphics.dropMips = 4; $cfg.graphics.textureBudgetMB = 1280 }
    'Quality'  { $cfg.graphics = $d.graphics; $cfg.performance = $d.performance; $cfg.graphics.output = '1920x1080' }
    'Safe'     { $cfg.graphics = $d.graphics; $cfg.performance = $d.performance
                 $cfg.performance.presentsBehind = $false; $cfg.performance.presentsAhead = 1; $cfg.performance.heapPassThreads = 1 }
  }
  $cfg.preset = $name
}

# The full environment for one start, in the order it is built: the measured base set, then the pages, then
# the user's overrides (an empty value removes a switch).
function Get-GameEnvironment($cfg) {
  $g = $cfg.graphics; $p = $cfg.performance
  $e = [ordered]@{
    VICTORY_LEVELS_ON_DEMAND = '1'; VICTORY_ASYNC_SUBMIT = '1'; VICTORY_QUEUE2 = '1'; VICTORY_INDIRECT_WINDOW = '1'
    VICTORY_TEXTURE_NO_WAIT = '1'; VICTORY_MERGE_GAP = '64'; VICTORY_MERGE_RUNS = '4096'; VICTORY_STAGING_POOL = '0'
    VICTORY_COPY_PLAIN = '1'; VICTORY_JOIN_PARTS = '1'; VICTORY_BACK_OWN_VIEW = '1'; VICTORY_INDIRECT_GATHER = '1'
    VICTORY_CARD_REHASH_RUNS = '1'; VICTORY_BLEND_INT_OFF = '1'; VICTORY_BVH_NO_HIT = '1'; VICTORY_WAVE_LDS_LOOSE = '0'
    VICTORY_AMBIENT = '1.2'; VICTORY_AMBIENT_AIR = '1.0'; VICTORY_AMBIENT_MARCH = '3'; VICTORY_PIPELINE_WAIT_MS = '10000'; VICTORY_BAKE_SOURCES = 'full'
    VICTORY_RENDER_SCALE = '0.5'; VICTORY_TEXTURE_BACK = '1'
    VICTORY_HOLD = '71B6330:1'; VICTORY_PATCH = '5AD8E60:E8DB605FFF:B800000100,5ABB240:E8FB3C61FF:B800000100'
    VICTORY_NAN_SCRUB = '1'; VICTORY_WIDE_MERGE = '1'
    VICTORY_WAVE_WIDE_ONLY = '369cbe906ea72764,2cc4c197ee29e291,6f225b641c5b0708,2da4beb386509b77,02384a60fda6f2d0'
    VICTORY_WINDOW_REUSE = '1'; VICTORY_HEAP_LOCKS = '1'; VICTORY_HEAP_WORKER = '1'; VICTORY_LOOKUP_CACHE = '1'
    VICTORY_ABSENT_ONCE = '1'; VICTORY_ABSENT_MS = '1000'; VICTORY_FILLS_PLAIN = '1'; VICTORY_CARD_CHANGED_LIST = '1'
    VICTORY_VIEW_KNOWN = '1'; VICTORY_DIRTY_4K = '1'; VICTORY_UNWATCHED_FRAMES = '2'
    VICTORY_TEXTURE_ROOM_PERCENT = '94'; VICTORY_TEXTURE_CATCHUP = '1'; VICTORY_TEXTURE_STAGE_MS = '180'
    VICTORY_HEAP_PASS_MARKED = '1'
    VICTORY_JOIN_COPIES = '1'   # adjacent title-memory copies joined: ~3% more frames walking (TRICKS 132)
    VICTORY_FRAME_LOG = '1'     # long frames logged in release builds too (session reports count stutters; no cost measured)
    VICTORY_GUARD_HOT = '50'    # blocks the game writes again right after their guard stay open 50 ms: outdoors 152 vs 164 ms a frame, 6 and 4 runs (2 Dec; 25 and 150 ms no better)
    VICTORY_LOW_VOLUMETRIC = '1' # volumetric fog at 128 px: outdoors 140 vs 164 ms, a little less haze, same picture otherwise (2 Dec)
  }
  # Ray-traced and volumetric passes left out (their hash list lives in the source tree).
  $rt = if ($cfg.paths.source) { Join-Path $cfg.paths.source 'scripts\rt_off_hashes.txt' } else { '' }
  if (-not $rt -or -not (Test-Path -LiteralPath $rt)) { $rt = Join-Path (Split-Path $PSScriptRoot -Parent) 'data\rt_off_hashes.txt' }   # shipped with the launcher
  if ($rt -and (Test-Path -LiteralPath $rt)) {
    # + the water's tiled light (2) and the heat haze (731a39171b568298: smears behind characters, cold-project-vi).
    $e.VICTORY_SKIP_PIPELINES = (Get-Content -LiteralPath $rt -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949,731a39171b568298'
  }
  # Graphics page
  $e.VICTORY_DISPLAY_MODE = $g.output
  $e.VICTORY_TEXTURE_DROP_MIPS = "$($g.dropMips)"
  if ([int]$g.textureMax -gt 0) { $e.VICTORY_TEXTURE_MAX = "$($g.textureMax)" }
  $e.VICTORY_TEXTURE_BUDGET_MB = "$($g.textureBudgetMB)"
  $e.VICTORY_TEXTURE_KEEP_MS = "$([int]([double]$g.textureKeepS * 1000))"
  if ([double]$g.sharpen -gt 0) { $e.VICTORY_SHARPEN = ('{0:0.##}' -f [double]$g.sharpen).Replace(',', '.') }
  if ([double]$g.dehaze -gt 0) { $e.VICTORY_DEHAZE = ('{0:0.###}' -f [double]$g.dehaze).Replace(',', '.') }
  if ([int]$g.maxAniso -gt 0) { $e.VICTORY_MAX_ANISO = "$($g.maxAniso)" }
  if ($g.frameGen) { $e.VICTORY_VI_FRAMEGEN = '1'; $e.VICTORY_VI_FRAMEGEN_X = "$($g.frameGenX)" }
  # The on-screen stats box (top left): full, the frame rate alone, or none. F1 in the game cycles it.
  switch ($g.overlay) { 'fps' { $e.VICTORY_FPS_COUNTER = 'fps' } 'off' { $e.VICTORY_FPS_COUNTER = '0' } }
  # Performance page
  if ($p.fillAheadKeep) { $e.VICTORY_FILL_AHEAD_KEEP = '1' }
  if ($p.cardSyncBatch) { $e.VICTORY_CARD_SYNC_BATCH = '1'; $e.VICTORY_CARD_HASH_LEN = '1'; $e.VICTORY_CARD_HASH_WIDE = '1' }
  if ($p.smallTextures) { $e.VICTORY_SMALL_TEXTURES = '1' }
  if ($p.uploadGuard) { $e.VICTORY_UPLOAD_GUARD = '1' }
  if ($p.ambientSettle) { $e.VICTORY_AMBIENT_SETTLE = '250,3' }
  if ($p.asyncPresent) { $e.VICTORY_ASYNC_PRESENT = '1' }
  if ($p.helperPriority) { $e.VICTORY_HELPER_PRIORITY = '1' }
  if ($p.presentsBehind) { $e.VICTORY_PRESENT_PLANES_BEHIND = '1'; $e.VICTORY_PRESENTS_AHEAD = "$($p.presentsAhead)" }
  if ($p.listUploadPool) { $e.VICTORY_LIST_UPLOAD_POOL = '1' }
  if ([int]$p.heapPassThreads -gt 1) { $e.VICTORY_HEAP_PASS_THREADS = "$($p.heapPassThreads)" }
  if ([int]$p.bakeSourcesMB -ne 64) { $e.VICTORY_BAKE_SOURCES_MB = "$($p.bakeSourcesMB)" }
  if ($p.stagingPool) { $e.VICTORY_STAGING_POOL = '1' }
  # Paths and logging
  if ($cfg.paths.cache) { $e.VICTORY_CACHE_DIR = $cfg.paths.cache }
  if ($cfg.paths.data) { $e.VICTORY_DATA_DIR = $cfg.paths.data }
  $e.VICTORY_LOG = $cfg.advanced.logLevel
  $e.NO_COLOR = '1'
  # Advanced overrides last
  foreach ($k in @($cfg.advanced.overrides.Keys)) {
    $v = "$($cfg.advanced.overrides[$k])"
    if ($v -eq '') { $e.Remove($k) } else { $e[$k] = $v }
  }
  $e
}

# Switches with a plain description, for the Advanced page's reference list.
$script:SwitchCatalog = @(
  @{ n = 'VICTORY_DISPLAY_MODE'; d = 'The TV size the game is told about (1280x720, 1920x1080, 960x540). The game renders at half of it.' }
  @{ n = 'VICTORY_RENDER_SCALE'; d = 'The game''s own upscaler scale. Only 0.5 is safe: 0.75 and 1.0 stop the game (tested 30 Nov).' }
  @{ n = 'VICTORY_TEXTURE_DROP_MIPS'; d = 'Largest texture levels left out: 2 fits a 4 GB card, 4 saves ~200 MB more but is blurrier.' }
  @{ n = 'VICTORY_TEXTURE_BUDGET_MB'; d = 'Card memory for textures. 1024 on a 4 GB card measured faster than 1536 outdoors (less over the card''s budget).' }
  @{ n = 'VICTORY_TEXTURE_MAX'; d = 'Longest side a texture keeps on the card (512 on 4 GB cards, 1024 on 6-11 GB; 0: no cap). Sharper than drop mips at the same memory.' }
  @{ n = 'VICTORY_AMBIENT_MARCH'; d = 'Caps the ray-marched fog to the room''s light (the milky veil; Dathinel, same 4 GB laptop). 0: off.' }
  @{ n = 'VICTORY_TEXTURE_KEEP_MS'; d = 'How long textures that left the screen stay. 8000: walking stutters 115 -> 26.' }
  @{ n = 'VICTORY_SHARPEN'; d = 'Contrast-adaptive sharpening of the game image, 0-1 (not the HUD).' }
  @{ n = 'VICTORY_DEHAZE'; d = 'A black point against the milky look, 0-0.2.' }
  @{ n = 'VICTORY_VI_FRAMEGEN'; d = 'Frames generated between the game''s own. Worth it from ~20 real fps; adds about half a frame of lag.' }
  @{ n = 'VICTORY_VI_FRAMEGEN_X'; d = 'Frames shown per rendered frame with frame generation (2-10).' }
  @{ n = 'VICTORY_PRESENT_PLANES_BEHIND'; d = 'Frames with the HUD go behind the queue: the game starts its next frame instead of waiting (~9% more fps).' }
  @{ n = 'VICTORY_PRESENTS_AHEAD'; d = 'Frames allowed to wait in line (1-4). 3 measured best; 1 gave uneven pacing.' }
  @{ n = 'VICTORY_HEAP_PASS_THREADS'; d = 'Threads that build descriptor views each frame (1-8). 4 measured best; 8 was slower.' }
  @{ n = 'VICTORY_LIST_UPLOAD_POOL'; d = 'Upload buffers reused instead of freed each frame (~4% more fps).' }
  @{ n = 'VICTORY_FILL_AHEAD_KEEP'; d = 'Reads of GPU results take the frame before''s instead of waiting (230 -> 138 ms a frame).' }
  @{ n = 'VICTORY_CARD_SYNC_BATCH'; d = 'Our own card passes batched (22 -> 5-7 ms of card time a frame).' }
  @{ n = 'VICTORY_SMALL_TEXTURES'; d = 'Small textures packed 4 KiB-aligned: no textures shown empty, ~300 MB less VRAM.' }
  @{ n = 'VICTORY_UPLOAD_GUARD'; d = 'Late texture uploads re-checked at submission (against rainbow / confetti skin).' }
  @{ n = 'VICTORY_AMBIENT_SETTLE'; d = 'Room light settles by the clock, not the frame count (fog cap no longer lags).' }
  @{ n = 'VICTORY_ASYNC_PRESENT'; d = 'Presents on a thread of their own.' }
  @{ n = 'VICTORY_HELPER_PRIORITY'; d = 'Our helper threads above normal priority.' }
  @{ n = 'VICTORY_BAKE_SOURCES_MB'; d = 'Megabytes a skin-bake draw may upload of its own textures first. 512 (presets) fixed black and red faces in the diner cutscene; 64 left them.' }
  @{ n = 'VICTORY_LEVELS_ON_DEMAND'; d = 'Texture levels given memory as needed. Off made fast turning much worse (167 vs 134 ms).' }
  @{ n = 'VICTORY_MAX_ANISO'; d = 'Anisotropic filtering cap (0 = the game''s own). 4 gave no speed.' }
  @{ n = 'VICTORY_RETIRE_LEAN'; d = 'Descriptor slots rewritten with the same object let it go at once. No gain measured.' }
  @{ n = 'VICTORY_INPLACE'; d = 'Title memory read in place, without copies. No gain measured.' }
  @{ n = 'VICTORY_LATE_WAIT_LISTS'; d = 'Lists in the air before a settle (256). 512/1024 gave more stutters.' }
  @{ n = 'VICTORY_SCRATCH_SPARE_MB'; d = 'Upload scratch kept spare (128). Higher changed nothing.' }
  @{ n = 'VICTORY_FPS_COUNTER'; d = 'The stats box in the top left: unset = full, fps = the frame rate alone, 0 = none. F1 in the game cycles it.' }
  @{ n = 'VICTORY_JOIN_COPIES'; d = 'Adjacent title-memory copies made as one: about 3% more frames while walking.' }
  @{ n = 'VICTORY_LOG'; d = 'Log detail: error, warn, info, debug.' }
)

function Get-SwitchDescription([string]$name) {
  $hit = $script:SwitchCatalog | Where-Object { $_.n -eq $name } | Select-Object -First 1
  if ($hit) { $hit.d } else { '' }
}

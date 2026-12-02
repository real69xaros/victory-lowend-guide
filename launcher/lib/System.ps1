# The system check: what this game is sensitive to on a laptop, each with a plain tip.

function Get-SystemReport {
  $r = [ordered]@{}
  try {
    $os = Get-CimInstance Win32_OperatingSystem
    $r['Windows'] = "$($os.Caption) $($os.Version)"
    $r['RAM'] = '{0:N1} GB total, {1:N1} GB free' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB)
  } catch {}
  try {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $r['CPU'] = "$($cpu.Name.Trim()) ($($cpu.NumberOfCores) cores, $($cpu.NumberOfLogicalProcessors) threads)"
  } catch {}
  try {
    $gpus = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Basic Render|Virtual' }
    $i = 1
    foreach ($g in $gpus) { $r["GPU $i"] = "$($g.Name), driver $($g.DriverVersion)"; $i++ }
  } catch {}
  try {
    $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode
    $r['GPU scheduling'] = if ($hags -eq 2) { 'ON (measured slower here: 6.4 -> 5.0 fps; turn off in Settings > Display > Graphics)' } else { 'off (good)' }
  } catch { $r['GPU scheduling'] = 'unknown' }
  try {
    $d = Get-PSDrive -Name C
    $r['Disk C:'] = '{0:N1} GB free{1}' -f ($d.Free / 1GB), $(if ($d.Free -lt 10GB) { ' (LOW: caches and logs need room)' } else { '' })
  } catch {}
  try {
    $plan = (powercfg /getactivescheme) -replace '^.*\((.*)\).*$', '$1'
    $r['Power plan'] = "$plan (plug the laptop in; Windows' Best performance mode helps)"
  } catch {}
  $r
}

# The apps using the most memory beside the game: the game slowed from 4.8 to 4.0 fps when Windows had to
# page it out for them.
function Get-HeavyApps([int]$top = 8) {
  $skip = 'victory|System|Idle|Memory Compression|Registry|svchost|explorer|dwm|csrss|wininit|lsass|services|smss|MsMpEng|powershell'
  Get-Process | Where-Object { $_.ProcessName -notmatch "^($skip)$" } |
    Group-Object ProcessName | ForEach-Object {
      [pscustomobject]@{ Name = $_.Name; MB = [int](($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB); Count = $_.Count }
    } | Sort-Object MB -Descending | Select-Object -First $top
}

function Get-FolderSizeGB([string]$path) {
  if (-not $path -or -not (Test-Path -LiteralPath $path)) { return 0 }
  [Math]::Round(((Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1GB), 2)
}

# A copy of the saves as a zip in Documents\VIctory save backups.
function Backup-Saves($cfg) {
  if (-not $cfg.paths.data -or -not (Test-Path -LiteralPath $cfg.paths.data)) { throw 'The save folder is not set.' }
  $dir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'VIctory save backups'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $zip = Join-Path $dir "saves-$(Get-Date -Format yyyyMMdd-HHmmss).zip"
  Compress-Archive -Path (Join-Path $cfg.paths.data '*') -DestinationPath $zip -Force
  $zip
}

# Free speed the PC leaves on the table, said on the Play page: what the players' reports showed again and again
# (hardware-accelerated GPU scheduling on, the Balanced power plan, frame generation at under 30 fps). Read once.
# The oldest engine build the presets are meant for (raise it when an engine change matters to every player).
$script:MinEngineDate = '2026-12-01'

# The game folder against the 1.0.2.1 file list (data\game-files-1.0.2.1.txt): files missing or of another size.
# A player's new game stopped on the loading screen on this engine and on Foxhound alike while the same engine
# started a new game here (2 Dec): a copy with a file missing or cut short does that, with no error.
# Sizes only (about a second); the list's SHA-256 is for a full check by hand.
function Test-GameFiles([string]$gameExe) {
  $r = [ordered]@{ Checked = 0; Missing = @(); WrongSize = @() }
  try {
    if (-not $gameExe -or -not (Test-Path -LiteralPath $gameExe)) { return $null }
    $dir = [IO.Path]::GetDirectoryName($gameExe)
    $list = Join-Path (Split-Path $PSScriptRoot -Parent) 'data\game-files-1.0.2.1.txt'
    if (-not (Test-Path -LiteralPath $list)) { return $null }
    foreach ($line in Get-Content -LiteralPath $list) {
      if ($line -match '^\s*#' -or $line -notmatch '^([0-9a-f]{64}) (\d+) (.+)$') { continue }
      $size = [int64]$Matches[2]; $rel = $Matches[3].Trim()
      $r.Checked++
      $p = Join-Path $dir ($rel -replace '/', '\')
      $f = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
      if (-not $f) { $r.Missing += $rel } elseif ($f.Length -ne $size) { $r.WrongSize += $rel }
    }
  } catch { return $null }
  $r
}

# One line on the game files for reports: '' when they could not be checked.
function Get-GameFilesLine([string]$gameExe) {
  $t = Test-GameFiles $gameExe
  if (-not $t -or -not $t.Checked) { return '' }
  $bad = @($t.Missing) + @($t.WrongSize)
  if (-not $bad.Count) { return "all $($t.Checked) of the 1.0.2.1 files present, sizes right" }
  if ($bad.Count * 2 -gt $t.Checked) { return "**another version than 1.0.2.1** ($($bad.Count) of $($t.Checked) files differ)" }
  $names = ($bad | Select-Object -First 4) -join ', '
  "**$(@($t.Missing).Count) missing, $(@($t.WrongSize).Count) of another size** of $($t.Checked) (1.0.2.1 list): $names$(if ($bad.Count -gt 4) { ', ...' })"
}

function Get-PerformanceTips($cfg) {
  if ($null -eq $script:PerfTipsCache) {
    $t = @()
    try {
      $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode
      if ($hags -eq 2) { $t += 'Turn off "Hardware-accelerated GPU scheduling" (Windows Settings > Display > Graphics): it measured slower with VIctory.' }
    } catch {}
    try {
      $plan = (powercfg /getactivescheme) -replace '^.*\((.*)\).*$', '$1'
      if ($plan -match 'Balanced|Ausgewogen|Equilibrado|Utbalansert|Équilibré|Bilanciato|Zrównoważony|Сбалансированная|Dengeli|Ισορροπημένο') {
        $t += "Power plan is ""$plan"": pick High performance (or Best performance under Settings > System > Power), and keep a laptop plugged in."
      }
    } catch {}
    try {
      # The game alone keeps 6-7 GB resident, the engine more: a 7 GB laptop ran out of memory before the world
      # every time (player reports, 1 Dec).
      $ram = (Get-HardwareInfo).RamGB
      if ($ram -gt 0 -and $ram -lt 12) { $t += "This PC has $ram GB of RAM: VIctory needs about 16 GB. With less, the game runs out of memory while it loads (it stops before the world)." }
    } catch {}
    try {
      $g = Test-GameFiles "$($cfg.paths.game)"
      if ($g -and $g.Checked -and (@($g.Missing).Count + @($g.WrongSize).Count)) {
        $bad = @($g.Missing) + @($g.WrongSize)
        if ($bad.Count * 2 -gt $g.Checked) {
          $t += "Game files: this copy is not version 1.0.2.1, the one VIctory is made and tested with ($($bad.Count) of $($g.Checked) files differ). Other versions may stop while loading."
        } else {
        $t += "Game files: $(@($g.Missing).Count) missing and $(@($g.WrongSize).Count) of the wrong size (e.g. $($bad[0])). A copy with a file missing or cut short stops on the loading screen with no error: copy the game again."
        }
      }
    } catch {}
    $script:PerfTipsCache = $t
  }
  $tips = @($script:PerfTipsCache)
  # An engine older than the fixes this launcher's presets are measured with (3 of 4 players in the first relay
  # reports, 1 Dec, ran the 28 Nov download: heap pass 141-378 ms a frame where a current build takes ~15).
  try {
    $exe = "$($cfg.paths.engine)"
    if ($exe -and (Test-Path -LiteralPath $exe)) {
      $built = (Get-Item -LiteralPath $exe).LastWriteTime
      if ($built -lt [datetime]$script:MinEngineDate) {
        $tips += "Your engine is from $($built.ToString('d MMM')): it misses the speed and crash fixes since then (several times faster on many PCs). Press Update and build engine (Updates page), then Pre-build shaders."
      }
    }
  } catch {}
  try {
    if ([int]$cfg.graphics.dropMips -le 1 -and -not [int]$cfg.graphics.textureMax -and (Get-HardwareInfo).VramMB -lt 11500) {
      $tips += 'Texture detail is high (drop mips ' + $cfg.graphics.dropMips + ') for this graphics card: 2 or more streams far less while you move (an 8 GB card went from 2 to 10 fps).'
    }
  } catch {}
  if ($cfg.graphics.frameGen) { $tips += 'Frame generation is on: at under about 30 real fps it adds lag and odd frames without making the game faster (Graphics page).' }
  $tips
}

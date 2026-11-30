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

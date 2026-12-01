# Settings: %LOCALAPPDATA%\VIctoryLauncher\settings.json (never inside the repository or the game folder).

$script:AppHome = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher'
$script:ConfigPath = Join-Path $script:AppHome 'settings.json'

function ConvertTo-Hashtable($o) {
  if ($null -eq $o) { return $null }
  if ($o -is [System.Management.Automation.PSCustomObject]) {
    $h = [ordered]@{}
    foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = ConvertTo-Hashtable $p.Value }
    return $h
  }
  if ($o -is [System.Collections.IEnumerable] -and $o -isnot [string]) { return @($o | ForEach-Object { ConvertTo-Hashtable $_ }) }
  $o
}

# Defaults with what was saved laid over them, so a newer launcher's new keys appear with their defaults.
function Merge-Config($defaults, $saved) {
  foreach ($k in @($saved.Keys)) {
    if ($defaults.Contains($k) -and $defaults[$k] -is [System.Collections.IDictionary] -and $saved[$k] -is [System.Collections.IDictionary] -and $k -ne 'overrides') {
      Merge-Config $defaults[$k] $saved[$k] | Out-Null
    } else { $defaults[$k] = $saved[$k] }
  }
  $defaults
}

function Read-Config {
  $d = New-DefaultConfig
  if (Test-Path -LiteralPath $script:ConfigPath) {
    try {
      $saved = ConvertTo-Hashtable (Get-Content -LiteralPath $script:ConfigPath -Raw | ConvertFrom-Json)
      if ($saved -is [System.Collections.IDictionary]) { $d = Merge-Config $d $saved }
      if ($d.advanced.overrides -isnot [System.Collections.IDictionary]) { $d.advanced.overrides = [ordered]@{} }
    } catch { Write-LauncherLog "settings.json could not be read, defaults used: $($_.Exception.Message)" }
  }
  Repair-Paths $d
  if (-not $d.paths.engine -or -not $d.paths.game -or -not $d.paths.source) { Find-Paths $d }
  # The old webhook (deleted by Discord) leaves saved configs: reports go to the relay (Get-ReportRelay).
  if ($d.reports -and $d.reports.Contains('webhook')) { $d.reports.Remove('webhook'); try { Save-Config $d } catch {} }
  # A random id that tells one player's reports from another's (nothing else about the PC is in it).
  if (-not $d.ui.reportId) { $d.ui.reportId = [guid]::NewGuid().ToString('N'); try { Save-Config $d } catch {} }
  # A shader cache the engine cannot write to (Program Files without administrator rights) is never filled:
  # every session translated every shader again, silently. It moves to the launcher's own folder.
  if ($d.paths.cache -and -not (Test-Writable $d.paths.cache)) {
    $own = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\shader-cache'
    Write-LauncherLog "Shader cache folder $($d.paths.cache) cannot be written to: using $own instead."
    $script:CacheMoved = $d.paths.cache
    $d.paths.cache = $own
    New-Item -ItemType Directory -Force $own | Out-Null
    try { Save-Config $d } catch {}
  }
  $d
}

# Whether this user can create files in a folder (made if missing). Program Files is not writable without
# administrator rights, and the engine does not say so when its writes there fail.
function Test-Writable([string]$dir) {
  try {
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force $dir -ErrorAction Stop | Out-Null }
    $probe = Join-Path $dir ".victory-write-test-$PID"
    [IO.File]::WriteAllText($probe, 'ok'); Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
    $true
  } catch { $false }
}

function Save-Config($cfg) {
  New-Item -ItemType Directory -Force $script:AppHome | Out-Null
  $cfg | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:ConfigPath -Encoding UTF8
}

# A path box holds a folder or file on this PC (C:\... or \\server\...): anything else (a web address pasted
# into Source tree, stray text) is dropped, so it is found again or asked for, instead of stopping the launcher.
function Repair-Paths($cfg) {
  foreach ($k in @($cfg.paths.Keys)) {
    $v = "$($cfg.paths[$k])".Trim().Trim('"')
    if ($v -and $v -notmatch '^([A-Za-z]:\\|\\\\)') {
      Write-LauncherLog "path '$k' is not a folder on this PC ($v): cleared"
      $v = ''
    }
    $cfg.paths[$k] = $v
  }
  if (-not $cfg.paths.logs) { $cfg.paths.logs = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\logs' }
}

# First start: look where this repository's scripts put things, and beside the launcher.
function Find-Paths($cfg) {
  $repo = Split-Path $PSScriptRoot -Parent | Split-Path -Parent
  if (-not $cfg.paths.source -and (Test-Path (Join-Path $repo 'Cargo.toml'))) { $cfg.paths.source = $repo }
  if (-not $cfg.paths.source) {
    $own = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\source'   # what Set up my PC and Get source clone
    if (Test-Path -LiteralPath (Join-Path $own 'Cargo.toml')) { $cfg.paths.source = $own }
  }
  $roots = @('C:\vi', (Join-Path $env:USERPROFILE 'code'), (Split-Path $repo -Parent)) | Where-Object { $_ -and (Test-Path $_) }
  if (-not $cfg.paths.engine) {
    $own = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\engine\victory.exe'   # what Set up my PC builds
    if (Test-Path -LiteralPath $own) { $cfg.paths.engine = $own }
  }
  if (-not $cfg.paths.engine) {
    foreach ($r in $roots) {
      foreach ($c in @('victory-build-skin\victory.exe', 'victory-build-skin\diag\victory.exe', 'victory-build-q\victory.exe')) {
        $p = Join-Path $r $c
        if (Test-Path -LiteralPath $p) { $cfg.paths.engine = $p; break }
      }
      if ($cfg.paths.engine) { break }
    }
  }
  if (-not $cfg.paths.cache) {
    foreach ($r in $roots) { $p = Join-Path $r 'victory-cache-skin'; if (Test-Path $p) { $cfg.paths.cache = $p; break } }
  }
  if (-not $cfg.paths.cache) {
    # None yet: one of the launcher's own, made now.
    $cfg.paths.cache = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\shader-cache'
    New-Item -ItemType Directory -Force $cfg.paths.cache | Out-Null
  }
  if (-not $cfg.paths.data) {
    foreach ($r in $roots) { foreach ($c in @('victory-data-dath', 'victory-data')) { $p = Join-Path $r $c; if (Test-Path $p) { $cfg.paths.data = $p; break } }; if ($cfg.paths.data) { break } }
  }
  if (-not $cfg.paths.game) {
    # victory.toml beside the engine source names the game folder
    foreach ($t in @((Join-Path $repo 'victory.toml')) + ($roots | ForEach-Object { Join-Path $_ 'victory\victory.toml' })) {
      if (Test-Path -LiteralPath $t) {
        $m = Select-String -LiteralPath $t -Pattern "^\s*game_dir\s*=\s*'(.+)'" | Select-Object -First 1
        if ($m) {
          $dir = $m.Matches[0].Groups[1].Value
          $exe = Get-ChildItem -LiteralPath $dir -Filter 'game_*.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1
          if ($exe) { $cfg.paths.game = $exe.FullName; break }
        }
      }
    }
  }
  if (-not $cfg.paths.game) { $found = Find-Game; if ($found) { $cfg.paths.game = $found } }
}

# Looks for game_scarlett_master.exe where a dump is usually kept: Desktop, Documents, Downloads and Games
# folders (three levels down), then each fixed drive's top two levels (system folders skipped).
function Find-Game {
  $name = 'game_scarlett_master.exe'
  $skip = '^(Windows|Program Files|Program Files \(x86\)|ProgramData|\$Recycle\.Bin|System Volume Information|Recovery|PerfLogs)$'
  $deep = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'), (Join-Path $env:USERPROFILE 'Downloads'), (Join-Path $env:USERPROFILE 'Games'))
  $drives = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue | ForEach-Object { "$($_.DeviceID)\" })
  foreach ($d in $drives) { foreach ($n in 'Games', 'XboxGames', 'vi', 'xbox-dump') { $deep += (Join-Path $d $n) } }
  foreach ($root in $deep | Where-Object { $_ -and (Test-Path -LiteralPath $_) }) {
    $hit = Get-ChildItem -LiteralPath $root -Filter $name -File -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) { return $hit.FullName }
  }
  foreach ($d in $drives) {
    foreach ($top in Get-ChildItem -LiteralPath $d -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch $skip }) {
      $hit = Get-ChildItem -LiteralPath $top.FullName -Filter $name -File -Recurse -Depth 1 -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($hit) { return $hit.FullName }
    }
  }
  $null
}

# What a path check says for the Play page: missing pieces, in plain words.
function Test-Paths($cfg) {
  $problems = @()
  if (-not $cfg.paths.game -or -not (Test-Path -LiteralPath $cfg.paths.game)) { $problems += 'Game executable not set (Settings > Paths).' }
  if (-not $cfg.paths.engine -or -not (Test-Path -LiteralPath $cfg.paths.engine)) { $problems += 'VIctory engine (victory.exe) not found. Build it on the Updates page or set its path.' }
  if ($cfg.paths.cache -and -not (Test-Path -LiteralPath $cfg.paths.cache)) { $problems += 'Shader cache folder does not exist: the first start translates every shader (slow).' }
  if ($script:CacheMoved) { $problems += "The shader cache was in a folder Windows does not let the game write to ($($script:CacheMoved)), so it was never saved. It now lives in the launcher's folder: press Pre-build shaders once." }
  if ($cfg.paths.data -and (Test-Path -LiteralPath $cfg.paths.data) -and -not (Test-Writable $cfg.paths.data)) { $problems += "The save folder cannot be written to ($($cfg.paths.data)): progress is not saved. Move it out of Program Files (Paths page)." }
  $problems
}

function Write-LauncherLog([string]$text) {
  try {
    New-Item -ItemType Directory -Force $script:AppHome | Out-Null
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $text" | Add-Content -LiteralPath (Join-Path $script:AppHome 'launcher.log') -Encoding UTF8
  } catch {}
}

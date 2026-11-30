# Starting the game under VIctory, one session folder per start, and reading its log while it runs.

# Starts the game. Returns @{ Process; Dir; Log } or throws with a plain reason.
function Start-Game($cfg) {
  $problems = @(Test-Paths $cfg)
  if ($problems.Count) { throw ($problems -join "`n") }
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $dir = Join-Path $cfg.paths.logs "session-$stamp-$($cfg.preset -replace '\s', '')"
  New-Item -ItemType Directory -Force $dir | Out-Null
  $envSet = Get-GameEnvironment $cfg
  $log = Join-Path $dir 'log.txt'
  $info = [ordered]@{
    started = (Get-Date).ToString('s'); preset = $cfg.preset; console = $cfg.graphics.console
    engine = $cfg.paths.engine; engineDate = (Get-Item -LiteralPath $cfg.paths.engine).LastWriteTime.ToString('s')
    environment = $envSet
  }
  $info | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dir 'session.json') -Encoding UTF8
  # The child inherits this process's environment: set it for the start only, then put it back.
  $before = @{}
  foreach ($k in $envSet.Keys) { $before[$k] = [Environment]::GetEnvironmentVariable($k, 'Process') }
  Get-ChildItem Env:VICTORY_* | ForEach-Object { if (-not $envSet.Contains($_.Name)) { $before[$_.Name] = $_.Value; Remove-Item "Env:$($_.Name)" } }
  try {
    foreach ($k in $envSet.Keys) { [Environment]::SetEnvironmentVariable($k, [string]$envSet[$k], 'Process') }
    $argList = @('run', ('"{0}"' -f $cfg.paths.game), '--execute', '--console', $cfg.graphics.console)
    $p = Start-Process -FilePath $cfg.paths.engine -ArgumentList $argList -WorkingDirectory (Split-Path $cfg.paths.engine) `
      -RedirectStandardError $log -RedirectStandardOutput (Join-Path $dir 'stdout.txt') -PassThru -WindowStyle Hidden
  } finally {
    foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k], 'Process') }
  }
  # The game ahead of background apps for CPU time (AboveNormal, not High: High starves Windows' input and audio).
  try { if ($cfg.performance.processPriority -ne 'Normal') { $p.PriorityClass = $cfg.performance.processPriority } } catch {}
  Write-LauncherLog "started $($cfg.preset) pid $($p.Id) -> $dir"
  @{ Process = $p; Dir = $dir; Log = $log; Offset = 0L; Fps = New-Object System.Collections.Generic.List[double]; Ms = New-Object System.Collections.Generic.List[double]; Problems = New-Object System.Collections.Generic.List[string]; Vram = 0 }
}

# Reads what the log gained since the last call and updates the session's figures.
function Update-Session($s) {
  if (-not (Test-Path -LiteralPath $s.Log)) { return }
  try {
    $fs = [IO.File]::Open($s.Log, 'Open', 'Read', 'ReadWrite')
    try {
      if ($fs.Length -lt $s.Offset) { $s.Offset = 0 }
      $null = $fs.Seek($s.Offset, 'Begin')
      $sr = New-Object IO.StreamReader($fs)
      $text = $sr.ReadToEnd()
      $s.Offset = $fs.Position
    } finally { $fs.Dispose() }
  } catch { return }
  foreach ($m in [regex]::Matches($text, '([0-9.]+) fps, ([0-9.]+) ms/frame')) {
    $s.Fps.Add([double]$m.Groups[1].Value); $s.Ms.Add([double]$m.Groups[2].Value)
  }
  foreach ($m in [regex]::Matches($text, "card's own in use at most (\d+) MB")) { $s.Vram = [int]$m.Groups[1].Value }
  foreach ($pat in @('device removed', 'DEVICE_REMOVED', 'panicked at', 'unhandled exception', 'the graphics driver reported an error')) {
    if ($text -match [regex]::Escape($pat) -and -not $s.Problems.Contains($pat)) { $s.Problems.Add($pat) }
  }
}

# What a finished session leaves: a summary line written into its folder.
function Close-Session($s) {
  $fps = @($s.Fps | Select-Object -Skip ([Math]::Min(30, [Math]::Max(0, $s.Fps.Count - 10))))
  $sum = [ordered]@{
    ended = (Get-Date).ToString('s'); exitCode = $(try { $s.Process.ExitCode } catch { $null })
    samples = $s.Fps.Count
    fpsMedian = $(if ($fps.Count) { ($fps | Sort-Object)[[int]($fps.Count / 2)] } else { 0 })
    fpsBest = $(if ($s.Fps.Count) { ($s.Fps | Measure-Object -Maximum).Maximum } else { 0 })
    vramMB = $s.Vram; problems = @($s.Problems)
  }
  try { $sum | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $s.Dir 'summary.json') -Encoding UTF8 } catch {}
  Write-LauncherLog "session ended: exit $($sum.exitCode), median $($sum.fpsMedian) fps, problems: $($sum.problems -join ', ')"
  $sum
}

function Get-Sessions($cfg) {
  if (-not (Test-Path -LiteralPath $cfg.paths.logs)) { return @() }
  Get-ChildItem -LiteralPath $cfg.paths.logs -Directory -Filter 'session-*' | Sort-Object Name -Descending | ForEach-Object {
    $sum = $null
    $sj = Join-Path $_.FullName 'summary.json'
    if (Test-Path -LiteralPath $sj) { try { $sum = Get-Content -LiteralPath $sj -Raw | ConvertFrom-Json } catch {} }
    [pscustomobject]@{
      Name = $_.Name; Path = $_.FullName; When = $_.CreationTime.ToString('dd MMM HH:mm')
      Preset = ($_.Name -replace '^session-\d{8}-\d{6}-?', '')
      Fps = $(if ($sum) { '{0:0.0}' -f [double]$sum.fpsMedian } else { '-' })
      Result = $(if ($sum -and $sum.problems.Count) { 'problem: ' + ($sum.problems -join ', ') } elseif ($sum) { "exit $($sum.exitCode)" } else { '-' })
    }
  }
}

# Older sessions beyond the number kept are deleted (the newest ones stay).
function Limit-Sessions($cfg) {
  $keep = [int]$cfg.ui.keepSessions
  if ($keep -lt 5) { return }
  Get-ChildItem -LiteralPath $cfg.paths.logs -Directory -Filter 'session-*' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -Skip $keep | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

# A zip to share when something goes wrong: the log's last 3,000 lines, the session's settings and a system
# summary. Your user name is replaced in every path.
function New-Report($cfg, [string]$sessionDir, [string]$note) {
  $tmp = Join-Path $env:TEMP "victory-report-$(Get-Date -Format yyyyMMddHHmmss)"
  New-Item -ItemType Directory -Force $tmp | Out-Null
  $scrub = { param($t) $t -replace [regex]::Escape($env:USERPROFILE), '%USERPROFILE%' -replace [regex]::Escape($env:USERNAME), '<user>' }
  if ($sessionDir -and (Test-Path (Join-Path $sessionDir 'log.txt'))) {
    & $scrub ((Get-Content -LiteralPath (Join-Path $sessionDir 'log.txt') -Tail 3000) -join "`n") | Set-Content (Join-Path $tmp 'log-tail.txt') -Encoding UTF8
    foreach ($f in 'session.json', 'summary.json') {
      $p = Join-Path $sessionDir $f
      if (Test-Path $p) { & $scrub (Get-Content -LiteralPath $p -Raw) | Set-Content (Join-Path $tmp $f) -Encoding UTF8 }
    }
  }
  & $scrub ((Get-SystemReport | Out-String)) | Set-Content (Join-Path $tmp 'system.txt') -Encoding UTF8
  if ($note) { $note | Set-Content (Join-Path $tmp 'what-happened.txt') -Encoding UTF8 }
  $zip = Join-Path ([Environment]::GetFolderPath('Desktop')) "victory-report-$(Get-Date -Format yyyyMMdd-HHmm).zip"
  Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $zip -Force
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  $zip
}

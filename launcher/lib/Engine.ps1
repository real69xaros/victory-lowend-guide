# Starting the game under VIctory, one session folder per start, and reading its log while it runs.

# Starts the game. Returns @{ Process; Dir; Log } or throws with a plain reason.
function Start-Game($cfg) {
  $problems = @(Test-Paths $cfg)
  if ($problems.Count) { throw ($problems -join "`n") }
  # The engine's DirectX 12 runtime (lib\Agility.ps1): without it an engine that asks for it cannot start.
  try { $ag = Confirm-Agility $cfg.paths.engine; Write-LauncherLog "DirectX 12 runtime: $ag" }
  catch { throw "The engine needs Microsoft's DirectX 12 runtime (D3D12Core.dll) and it could not be fetched: $($_.Exception.Message). Check the internet connection and press PLAY again." }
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
function New-Report($cfg, [string]$sessionDir, [string]$note, [string]$outDir = '') {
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
  if (-not $outDir) { $outDir = [Environment]::GetFolderPath('Desktop') }
  $zip = Join-Path $outDir "victory-report-$(Get-Date -Format yyyyMMdd-HHmmss).zip"
  Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $zip -Force
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  $zip
}

# What a session's log says of the world (frames with over 500 draws): medians of where the time went, the
# long frames and the shader cache.
function Get-SessionStats([string]$log) {
  $st = [ordered]@{ worldSamples = 0 }
  if (-not (Test-Path -LiteralPath $log)) { return $st }
  $rows = New-Object System.Collections.Generic.List[object]
  $long250 = 0; $long900 = 0; $hits = $null; $misses = $null
  $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'); $sr = New-Object IO.StreamReader($fs)
  try { $all = $sr.ReadToEnd() } finally { $sr.Dispose(); $fs.Dispose() }
  foreach ($l in $all -split "`n") {
    if ($l -match '([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing: copies ([0-9.]+) ms [0-9.]+ MB, textures ([0-9.]+) ms .*?; ([0-9.]+) on the GPU; ([0-9.]+) copying back.*?(\d+) draws/frame.*?passes ([0-9.]+) ms') {
      if ([int]$Matches[8] -gt 500) { $rows.Add(@([double]$Matches[1], [double]$Matches[2], [double]$Matches[3], [double]$Matches[4], [double]$Matches[5], [double]$Matches[7], [double]$Matches[8], [double]$Matches[9])) }
    } elseif ($l -match 'long frame \d+ at [0-9.]+ s: (\d+) ms') {
      if ([int]$Matches[1] -gt 900) { $long900++ } elseif ([int]$Matches[1] -gt 250) { $long250++ }
    } elseif ($l -match 'shaders from the cache and translated so far hits=(\d+) misses=(\d+)') {
      $hits = [int]$Matches[1]; $misses = [int]$Matches[2]
    }
  }
  # The first world minutes are loading (shaders, the driver's pipelines): with enough play after them, the
  # medians leave out the first 90 s of world lines (one every ~5 s), else the first third.
  $st.loadingLeftOut = 0
  if ($rows.Count -ge 30) { $st.loadingLeftOut = 18 } elseif ($rows.Count -ge 6) { $st.loadingLeftOut = [int]($rows.Count / 3) }
  if ($st.loadingLeftOut) { $rows = [System.Collections.Generic.List[object]]@($rows | Select-Object -Skip $st.loadingLeftOut) }
  $med = { param($i) $v = @($rows | ForEach-Object { $_[$i] } | Sort-Object); if ($v.Count) { $v[[int]($v.Count / 2)] } else { 0 } }
  $st.worldSamples = $rows.Count
  foreach ($n in @(@('fps', 0), @('msFrame', 1), @('preparing', 2), @('copies', 3), @('textures', 4), @('copyingBack', 5), @('draws', 6), @('heapPass', 7))) {
    $st[$n[0]] = & $med $n[1]
  }
  $st.long250 = $long250; $st.long900 = $long900; $st.cacheHits = $hits; $st.cacheMisses = $misses
  $st
}

# After a play: the report zip and a summary sent to the developer's Discord channel (ui.sendReports, on by
# default; off on the Logs page). Nothing is sent for a start that never drew a frame of the game's.
# Where reports go: the launcher's own relay address, never one from a saved config (old configs hold a webhook
# that Discord has deleted).
function Get-ReportRelay { "$((New-DefaultConfig).reports.relay)" }

function Send-SessionReport($cfg, [string]$sessionDir, $sum, [string]$version) {
  $hook = Get-ReportRelay
  if (-not $cfg.ui.sendReports -or -not $hook) { return 'off' }
  if (-not $sum -or [int]$sum.samples -lt 3) { return 'too short' }
  $stats = Get-SessionStats (Join-Path $sessionDir 'log.txt')
  $sys = Get-SystemReport
  $hw = Get-HardwareInfo
  $info = $null; try { $info = Get-Content -LiteralPath (Join-Path $sessionDir 'session.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch {}
  $e = if ($info) { $info.environment } else { $null }
  # Played from the start to the log's last line (a report sent late is not counted to now).
  $ended = try { (Get-Item -LiteralPath (Join-Path $sessionDir 'log.txt') -ErrorAction Stop).LastWriteTime } catch { Get-Date }
  $mins = if ($info) { [Math]::Max(0, [int](($ended - [datetime]$info.started).TotalMinutes)) } else { 0 }
  $cpu = "$($sys['CPU'])"; $vram = [Math]::Round($hw.VramMB / 1024)
  # The engine's build date: an old download (the 28 Nov release) explained most slow reports on 1 Dec.
  $engineLine = 'engine ?'
  try {
    $ed = [datetime]$info.engineDate
    $engineLine = "engine $($ed.ToString('yyyy-MM-dd HH:mm'))$(if ($script:MinEngineDate -and $ed -lt [datetime]$script:MinEngineDate) { ' **OLD**' })"
  } catch {}
  $hags = ("$($sys['GPU scheduling'])" -split ' ')[0]; $plan = ("$($sys['Power plan'])" -split ' \(')[0]
  $lines = @(
    "**Launcher $version** | player ``$($cfg.ui.reportId.Substring(0, 8))`` | preset **$($cfg.preset)** | $mins min | $engineLine"
    "PC: $cpu | $($hw.GpuName) $vram GB | $($hw.RamGB) GB RAM | GPU scheduling $hags | $plan"
    "Settings: $(if ($e) { "$($e.VICTORY_DISPLAY_MODE), drop mips $($e.VICTORY_TEXTURE_DROP_MIPS), budget $($e.VICTORY_TEXTURE_BUDGET_MB) MB, frame gen $(if ($e.VICTORY_VI_FRAMEGEN) { 'on' } else { 'off' }), heap threads $($e.VICTORY_HEAP_PASS_THREADS)" } else { '?' })"
    "Result: $(if ($stats.worldSamples) { "in the world **$($stats.fps) fps**" } else { '**never reached the world**' }) | all frames incl. menus and loading: median $($sum.fpsMedian), best $($sum.fpsBest) | $($sum.vramMB) MB VRAM | exit $($sum.exitCode)$(if (@($sum.problems).Count) { " | PROBLEMS: $(@($sum.problems) -join ', ')" })"
  )
  if ($stats.worldSamples) {
    $stut = if ($stats.long250 + $stats.long900 -gt 0 -or ($e -and $e.VICTORY_FRAME_LOG -eq '1')) { "stutters >250 ms $($stats.long250), >900 ms $($stats.long900)" } else { 'stutters not logged by this build' }
    $lines += "World ($($stats.worldSamples) samples after $($stats.loadingLeftOut) of loading): $($stats.fps) fps, $($stats.msFrame) ms/frame, preparing $($stats.preparing) (copies $($stats.copies), textures $($stats.textures)), copying back $($stats.copyingBack), heap pass $($stats.heapPass), $($stats.draws) draws | $stut"
  } else { $lines += 'World: never reached (no frame with over 500 draws in the log)' }
  if ($null -ne $stats.cacheHits) { $lines += "Shader cache: $($stats.cacheHits) found, $($stats.cacheMisses) translated" }
  try { $gf = Get-GameFilesLine "$($cfg.paths.game)"; if ($gf) { $lines += "Game files: $gf" } } catch {}
  $content = ($lines -join "`n")
  if ($content.Length -gt 1900) { $content = $content.Substring(0, 1900) }
  $zip = New-Report $cfg $sessionDir '' $env:TEMP
  try {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds(60)
    # Cloudflare in front of the relay turns away requests with no User-Agent (403).
    [void]$client.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', "VIctoryLauncher/$version (Windows; PowerShell)")
    $form = New-Object System.Net.Http.MultipartFormDataContent
    $form.Add((New-Object System.Net.Http.StringContent($content, [Text.Encoding]::UTF8)), 'content')
    $bytes = [IO.File]::ReadAllBytes($zip)
    $file = New-Object System.Net.Http.ByteArrayContent(, $bytes)
    $file.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse('application/zip')
    $form.Add($file, 'report', (Split-Path $zip -Leaf))
    $resp = $client.PostAsync($hook, $form).GetAwaiter().GetResult()
    $code = [int]$resp.StatusCode
    $client.Dispose()
    if ($code -ge 200 -and $code -lt 300) {
      try { Set-Content -LiteralPath (Join-Path $sessionDir 'reported.txt') -Value (Get-Date -Format s) } catch {}
      'sent'
    } else { "not sent (HTTP $code)" }
  } finally { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue }
}

# At the launcher's start: the sessions of the last two days that ended with no report sent (the launcher was
# closed before the game, or there was no internet) are sent now, newest first, at most three.
function Send-PendingReports($cfg, [string]$version) {
  if (-not $cfg.ui.sendReports -or -not (Get-ReportRelay)) { return 'off' }
  if (Get-Process victory -ErrorAction SilentlyContinue) { return 'game running' }
  if (-not (Test-Path -LiteralPath $cfg.paths.logs) -or -not $cfg.ui.pendingSince) { return 'none' }
  $sent = 0
  $dirs = Get-ChildItem -LiteralPath $cfg.paths.logs -Directory -Filter 'session-*' -ErrorAction SilentlyContinue |
    Where-Object { $_.CreationTime -gt (Get-Date).AddDays(-2) -and $_.CreationTime -gt [datetime]$cfg.ui.pendingSince -and -not (Test-Path -LiteralPath (Join-Path $_.FullName 'reported.txt')) -and (Test-Path -LiteralPath (Join-Path $_.FullName 'log.txt')) } |
    Sort-Object Name -Descending | Select-Object -First 3
  foreach ($d in $dirs) {
    $sum = $null
    try { $sum = Get-Content -LiteralPath (Join-Path $d.FullName 'summary.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch {}
    if (-not $sum) {
      # The launcher was closed while the game ran: the figures come from the log.
      $st = Get-SessionStats (Join-Path $d.FullName 'log.txt')
      $all = @([regex]::Matches((Get-Content -LiteralPath (Join-Path $d.FullName 'log.txt') -Raw), '([0-9.]+) fps, [0-9.]+ ms/frame') | ForEach-Object { [double]$_.Groups[1].Value })
      $sum = [pscustomobject]@{ exitCode = 'launcher closed first'; samples = $all.Count; fpsMedian = $st.fps
                                fpsBest = $(if ($all.Count) { ($all | Measure-Object -Maximum).Maximum } else { 0 }); vramMB = 0; problems = @() }
    }
    $r = Send-SessionReport $cfg $d.FullName $sum "$version (sent late)"
    if ($r -eq 'too short') { try { Set-Content -LiteralPath (Join-Path $d.FullName 'reported.txt') -Value 'too short' } catch {} }
    if ($r -eq 'sent') { $sent++ }
  }
  "$sent sent late"
}

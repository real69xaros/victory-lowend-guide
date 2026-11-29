[CmdletBinding()]
param(
    [string]$RunsDir = 'C:\vi\runs',
    [string]$RunDir,
    [string]$OutDir = (Get-Location).Path,
    [string]$Symptom
)

$ErrorActionPreference = 'Stop'
if (!$RunDir) {
    $latest = Get-ChildItem -LiteralPath $RunsDir -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'log.txt') -PathType Leaf } |
        Sort-Object { (Get-Item -LiteralPath (Join-Path $_.FullName 'log.txt')).LastWriteTimeUtc } -Descending |
        Select-Object -First 1
    if (!$latest) { throw 'No run with a log.txt was found. Set -RunDir to the session folder.' }
    $RunDir = $latest.FullName
}
$log = Join-Path $RunDir 'log.txt'
if (!(Test-Path -LiteralPath $log -PathType Leaf)) { throw 'The selected session does not contain log.txt.' }

$framePattern = '(?<fps>[0-9.]+) fps, (?<ms>[0-9.]+) ms/frame \((?<prep>[0-9.]+) preparing: copies (?<copy>[0-9.]+) ms (?<mb>[0-9.]+) MB, textures (?<tex>[0-9.]+) ms [0-9.]+ MB; (?<gpu>[0-9.]+) on the GPU; (?<back>[0-9.]+) copying back [0-9.]+ MB\), (?<draws>[0-9]+) draws/frame'
$stallPattern = 'long frame (?<frame>[0-9]+) at (?<seconds>[0-9.]+) s: (?<ms>[0-9]+) ms'
$budgetPattern = 'the card: (?<used>[0-9]+) MB in use of a budget of (?<budget>[0-9]+) MB'
$signals = [ordered]@{
    'Device removed or suspended' = 'device instance has been suspended|host device went|DXGI_ERROR_DEVICE_REMOVED'
    'Host pipeline refused' = 'host pipeline refused'
    'Shader translation failed' = 'shader does not translate'
    'Texture upload deferred for room' = 'textures picked by index: the card has no room'
    'Texture changed after upload' = 'texture picked by index changed after its upload'
    'Copy skipped after mip reduction' = 'copy with a texture whose host copy leaves out levels skipped'
    'Texture upload overlaps a recorded host write' = 'texture upload overlaps a recorded host write'
    'Texture detile failed' = 'texture not detiled'
    'Allocation failed' = '0x8007000E|out of memory'
}
$counts = @{}
$frames = [Collections.Generic.List[object]]::new()
$stalls = [Collections.Generic.List[object]]::new()
$shaders = [Collections.Generic.HashSet[string]]::new()
$budget = $null
foreach ($line in [IO.File]::ReadLines((Resolve-Path -LiteralPath $log).Path)) {
    if ($line -match $framePattern) {
        $frames.Add([pscustomobject]@{ fps=[double]$Matches.fps; ms=[double]$Matches.ms; prep=[double]$Matches.prep; copy=[double]$Matches.copy; mb=[double]$Matches.mb; tex=[double]$Matches.tex; gpu=[double]$Matches.gpu; back=[double]$Matches.back; draws=[int]$Matches.draws })
    }
    if ($line -match $stallPattern) {
        $stall = [ordered]@{ frame=[int]$Matches.frame; seconds=[double]$Matches.seconds; ms=[int]$Matches.ms }
        if ($line -match 'copies ([0-9.]+) ms ([0-9.]+) MB') { $stall.copy_ms = [double]$Matches[1]; $stall.copy_MiB = [double]$Matches[2] }
        if ($line -match 'faults: ([0-9]+) page, ([0-9]+) guard') { $stall.page_faults = [int]$Matches[1]; $stall.guard_faults = [int]$Matches[2] }
        $stalls.Add([pscustomobject]$stall)
    }
    if ($line -match $budgetPattern) {
        $budget = [ordered]@{ used_MiB=[int]$Matches.used; windows_budget_MiB=[int]$Matches.budget; source='periodic texture memory log' }
    }
    if (!$budget -and $line -match 'card.s own: budget (?<budget>[0-9]+) MB, in use (?<used>[0-9]+) MB') {
        $budget = [ordered]@{ used_MiB=[int]$Matches.used; windows_budget_MiB=[int]$Matches.budget; source='startup or device diagnostic' }
    }
    foreach ($key in $signals.Keys) {
        if ($line -match $signals[$key]) { $counts[$key] = 1 + [int]$counts[$key] }
    }
    # The game logs only the first 200 of these (then every 1000th); its changed= field is the running total.
    if ($line -match 'changed after its upload.*\bchanged=(?<n>[0-9]+)') {
        $counts['Texture changed after upload'] = [math]::Max([int]$counts['Texture changed after upload'], [int]$Matches.n)
    }
    if ($line -match 'changed after its upload.*\blooks=4\b') { $counts['Texture change caught at or after the last scheduled look'] = 1 + [int]$counts['Texture change caught at or after the last scheduled look'] }
    if ($line -match 'host pipeline refused.*?shaders=\[(?<shaders>(?:(?:compute|pixel|vertex|mesh|geometry|amplification|hull|domain) [0-9a-f]{16}(?:, )?)+)\]') {
        [void]$shaders.Add($Matches.shaders)
    }
}
$world = @($frames | Where-Object draws -ge 3000 | Select-Object -Last 40)
$recent = @($frames | Select-Object -Last 40)
$sample = if ($world.Count) { $world } else { $recent }
$summary = $null
if ($sample.Count) {
    $summary = [ordered]@{ sample_count=$sample.Count; scope=$(if ($world.Count) { 'Recent periodic samples with at least 3000 draws per frame' } else { 'Recent periodic samples, gameplay unconfirmed' }) }
    foreach ($field in 'fps','ms','prep','copy','tex','gpu','back','draws') {
        $sorted = @($sample | ForEach-Object { $_.$field } | Sort-Object)
        $mid = [int][math]::Floor($sorted.Count / 2)
        $median = if ($sorted.Count % 2) { $sorted[$mid] } else { ($sorted[$mid - 1] + $sorted[$mid]) / 2 }
        $summary["median_$field"] = [math]::Round($median, 2)
    }
}
$cpu = @(Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | ForEach-Object { $_.Name.Trim() })
$gpu = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { [ordered]@{ name=$_.Name; driver=$_.DriverVersion } })
$ram = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).TotalPhysicalMemory
$memoryLog = Join-Path $RunDir 'memory.csv'
$processMemory = $null
if (Test-Path -LiteralPath $memoryLog -PathType Leaf) {
    $rows = @(Import-Csv -LiteralPath $memoryLog | Where-Object { $_.t -match '^\d+$' })
    if ($rows.Count) {
        $processMemory = [ordered]@{
            samples=$rows.Count
            peak_dedicated_MiB=($rows | ForEach-Object { [int]$_.dedicated_mb } | Measure-Object -Maximum).Maximum
            peak_shared_MiB=($rows | ForEach-Object { [int]$_.shared_mb } | Measure-Object -Maximum).Maximum
            peak_private_MiB=($rows | ForEach-Object { [int]$_.private_mb } | Measure-Object -Maximum).Maximum
        }
    }
}
$report = [ordered]@{
    schema='victory-session-report/v1'
    collected_utc=[DateTime]::UtcNow.ToString('o')
    symptom=$Symptom
    hardware=[ordered]@{ cpu=$cpu; gpu=$gpu; system_ram_GiB=$(if ($ram) { [math]::Round($ram / 1GB) }); windows_build=[Environment]::OSVersion.Version.Build }
    timing_note='Periodic aggregate samples, not individual frames. Do not compare FPS across different scenes. CPU and GPU timings can overlap.'
    timing_summary=$summary
    latest_timing_samples=$sample
    dxgi_local_latest=$budget
    sampled_process_memory=$processMemory
    warnings=$counts
    refused_shaders=@($shaders | Sort-Object | Select-Object -First 30)
    longest_logged_frames=@($stalls | Sort-Object ms -Descending | Select-Object -First 12)
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$out = Join-Path $OutDir ('victory-report-' + [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss-fff') + '.json')
$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $out -Encoding UTF8
(Get-Item -LiteralPath $out).FullName

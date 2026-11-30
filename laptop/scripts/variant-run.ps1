# One measured -Fast diagnostic run of a given exe with extra env, fresh cache/save copies.
#   & variant-run.ps1 -Name fg2 -Exe C:\...\victory.exe -Set @{ VICTORY_VI_FRAMEGEN='1' } -Seconds 181
param([Parameter(Mandatory)][string]$Name, [string]$Exe = 'C:\vi\victory-build-dath9\diag\victory.exe',
      [hashtable]$Set = @{}, [int]$Seconds = 181, [string]$Keys, [string]$Frames)
$ErrorActionPreference = 'Stop'
# One test at a time: a named system mutex every run takes (two batches started the game twice on 29 Nov).
$mutex = New-Object System.Threading.Mutex($false, 'Global\VictoryTestRun')
if (-not $mutex.WaitOne([TimeSpan]::FromMinutes(120))) { throw 'Another test run holds the lock' }
try {
for ($i = 0; $i -lt 60 -and (Get-Process victory -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 1 }
if (Get-Process victory, cargo, rustc -ErrorAction SilentlyContinue) { throw 'Game or build active' }
$code = 'C:\vi'
$envSet = @{}
foreach ($line in Get-Content "$code\runs\beast-env.txt") {
  if ($line -match '^\s*\W?(VICTORY_[A-Z0-9_]+)\s*=(.*)$') { $envSet[$Matches[1]] = $Matches[2].Trim() }
}
$envSet.VICTORY_SKIP_PIPELINES = (Get-Content "$code\victory-dath\scripts\rt_off_hashes.txt" -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
$envSet.VICTORY_LOG = 'info'
foreach ($k in $Set.Keys) { $envSet[$k] = $Set[$k] }
$name = "$Name-$(Get-Date -Format yyyyMMdd-HHmmss)"
$base = Join-Path $env:TEMP $name
New-Item -ItemType Directory -Path $base | Out-Null
$cacheSrc = "$code\victory-cache-dath2"
if ($envSet.ContainsKey('VICTORY_CACHE_SRC')) { $cacheSrc = $envSet.VICTORY_CACHE_SRC; $envSet.Remove('VICTORY_CACHE_SRC') }
Copy-Item -LiteralPath $cacheSrc -Destination "$base\cache" -Recurse
Copy-Item -LiteralPath "$code\victory-data-dath" -Destination "$base\data" -Recurse
$envSet.VICTORY_CACHE_DIR = "$base\cache"
$envSet.VICTORY_DATA_DIR = "$base\data"
Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
Write-Output "Run $name for $Seconds s"
$extraArgs = @{}
if ($Keys) { $extraArgs.Keys = $Keys }
if ($Frames) { $extraArgs.Frames = $Frames }
& "$code\runs\victory-test.ps1" -Name $name -Seconds $Seconds -Exe $Exe -Env $envSet -Extra @('--console', 'series-s') -WorkDir "$code\victory" @extraArgs
Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 5
Remove-Item -Recurse -Force $base -ErrorAction SilentlyContinue
Write-Output "done vt-$name"
} finally {
  # The run's cache/save copies go whatever happened (failed runs had filled the disk on 30 Nov).
  if ($base -and (Test-Path $base)) {
    Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
    Remove-Item -Recurse -Force $base -ErrorAction SilentlyContinue
  }
  $mutex.ReleaseMutex(); $mutex.Dispose()
}

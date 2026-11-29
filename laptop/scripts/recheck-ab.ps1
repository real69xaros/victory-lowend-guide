# A/B: -Fast diagnostic as is (A) vs + periodic recheck of uploaded textures picked by index (B).
# B: VICTORY_HEAP_RECHECK_EVERY=200 (textures rewritten >576 frames after upload get re-uploaded instead of
# staying stale) + VICTORY_RECHECK_SOON=1 (a texture found changed is looked at again next frame, not 4 later).
param([int]$Seconds = 301, [string[]]$Variants = @('A', 'B'))
$ErrorActionPreference = 'Stop'
if (Get-Process victory, cargo, rustc -ErrorAction SilentlyContinue) { throw 'Game or build active' }
$code = 'C:\vi'
$exe = "$code\victory-build-dath9\diag\victory.exe"
$stamp = Get-Date -Format yyyyMMdd-HHmmss
foreach ($v in $Variants) {
  $envSet = @{}
  foreach ($line in Get-Content "$code\runs\beast-env.txt") {
    if ($line -match '^\s*\W?(VICTORY_[A-Z0-9_]+)\s*=(.*)$') { $envSet[$Matches[1]] = $Matches[2].Trim() }
  }
  $envSet.VICTORY_SKIP_PIPELINES = (Get-Content "$code\victory-dath\scripts\rt_off_hashes.txt" -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
  $envSet.VICTORY_LOG = 'info'
  if ($v -eq 'B') { $envSet.VICTORY_HEAP_RECHECK_EVERY = '200'; $envSet.VICTORY_RECHECK_SOON = '1' }
  $name = "recheck-$stamp-$v"
  $base = Join-Path $env:TEMP $name
  New-Item -ItemType Directory -Path $base | Out-Null
  Copy-Item -LiteralPath "$code\victory-cache-dath2" -Destination "$base\cache" -Recurse
  Copy-Item -LiteralPath "$code\victory-data-dath" -Destination "$base\data" -Recurse
  $envSet.VICTORY_CACHE_DIR = "$base\cache"
  $envSet.VICTORY_DATA_DIR = "$base\data"
  Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  Write-Output "Run $name for $Seconds s"
  & "$code\runs\victory-test.ps1" -Name $name -Seconds $Seconds -Exe $exe -Env $envSet -Extra @('--console', 'series-s') -WorkDir "$code\victory"
  Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep -Seconds 5
  Remove-Item -Recurse -Force $base -ErrorAction SilentlyContinue
}
Write-Output "done $stamp"

# Warm victory-cache-skin for the skin build: translate the shader hashes the title used (shader-names.txt) into it.
$ErrorActionPreference = 'Stop'
$mutex = New-Object System.Threading.Mutex($false, 'Global\VictoryTestRun')
if (-not $mutex.WaitOne([TimeSpan]::FromMinutes(240))) { throw 'lock' }
try {
  for ($i = 0; $i -lt 60 -and (Get-Process victory -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
  $exe = 'C:\vi\victory-build-skin\victory.exe'
  Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  foreach ($line in Get-Content 'C:\vi\runs\beast-env.txt') {
    if ($line -match '^\s*\W?(VICTORY_[A-Z0-9_]+)\s*=(.*)$') { Set-Item "Env:$($Matches[1])" $Matches[2].Trim() }
  }
  $env:VICTORY_SKIP_PIPELINES = (Get-Content 'C:\vi\victory-dath\scripts\rt_off_hashes.txt' -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
  $env:VICTORY_CACHE_DIR = 'C:\vi\victory-cache-skin'
  $env:VICTORY_HOST_WAVE = '32'
  # must match the run's host view heap (log: 1000000 views -> null slot 999999), or every lookup misses
  $env:VICTORY_VIEW_LIMIT = '999999'
  $ErrorActionPreference = 'Continue'
  & $exe translate 'D:\Games\xbox-dump\shaders.rpf' --warm 'C:\vi\runs\shader-names.txt' --jobs 8 *> 'C:\vi\runs\warm-skin.log'
  Get-Content 'C:\vi\runs\warm-skin.log' -Tail 3
} finally { $mutex.ReleaseMutex(); $mutex.Dispose() }

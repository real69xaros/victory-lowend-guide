# Several 12-minute runs one after another; each may pick its build (x = 'dath9' -> C:\vi\victory-build-dath9). Edit $runs.
$b = @{}; (Get-Content C:\vi\runs\beast-env.txt) -replace '^\uFEFF','' | Where-Object { $_ -match '=' } | ForEach-Object { $k, $v = $_ -split '=', 2; $b[$k.Trim()] = $v.Trim() }
$b['VICTORY_SKIP_PIPELINES'] = (Get-Content C:\vi\victory-dath\scripts\rt_off_hashes.txt -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
$runs = [ordered]@{
  'FETCH2' = @{ x = 'dath7'; VICTORY_CARD_FETCH_INFLIGHT = '1' }
  'WIDE1'  = @{ x = 'dath8'; VICTORY_WIDE_COPY = '1' }
  'PRIO1'  = @{ x = 'dath8'; VICTORY_HELPER_PRIORITY = '1' }
  'THR1'   = @{ x = 'dath8'; VICTORY_HELPER_PRIORITY = '1'; VICTORY_WIDE_THREADS = '6' }
}
foreach ($name in $runs.Keys) {
  $e = $b.Clone(); $x = 'dath7'
  foreach ($k in $runs[$name].Keys) { if ($k -eq 'x') { $x = $runs[$name][$k] } else { $e[$k] = $runs[$name][$k] } }
  $exe = "C:\vi\victory-build-$x\diag\victory.exe"
  while (Get-Process victory -ErrorAction SilentlyContinue) { Start-Sleep 5 }
  Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  & C:\vi\runs\victory-test.ps1 -Name $name -Seconds 720 -Exe $exe -Env $e -Extra @('--console', 'series-s') -WorkDir 'C:\vi\victory'
  $log = "C:\vi\runs\vt-$name\log.txt"
  $l = Get-Content $log | Select-String ' fps, ' | Where-Object { $_.Line -match ' [0-9]\.[0-9] fps, ' } | Select-Object -Last 40
  $avg = ($l | ForEach-Object { [double]([regex]::Match($_.Line, ' ([0-9.]+) fps, ').Groups[1].Value) } | Measure-Object -Average).Average
  "$name avg fps: $avg $(Get-Content "C:\vi\runs\vt-$name\memory.csv" -Tail 1)" | Out-File -Append -Encoding utf8 C:\vi\runs\g10-summary.txt
}

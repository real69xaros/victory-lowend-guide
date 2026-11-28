# Moving in the world: the usual Enter presses to get in, then W held (1 s at a time, every second) from 420 s
# to 700 s with a turn (L) every 10 s, so the frame log covers walking while new places stream in.
# MOVEF: current -Fast (dath7). MOVET: trustno1 (tn2) with T1's settings. After trustno1's T2.
while (-not ((Test-Path 'C:\vi\runs\vt-T2\memory.csv') -and (Select-String -Path 'C:\vi\runs\vt-T2\memory.csv' -Pattern '^end:' -Quiet))) { Start-Sleep 30 }
$keys = @('15:Enter','25:Enter','35:Enter','45:Enter','55:Enter','70:Enter','90:Enter','110:Enter')
for ($t = 420; $t -le 700; $t++) { $keys += "${t}:W"; if ($t % 10 -eq 5) { $keys += "${t}.5:L" } }
$keyList = $keys -join ','
$f = @{}; (Get-Content C:\vi\runs\beast-env.txt) -replace '^\uFEFF','' | Where-Object { $_ -match '=' } | ForEach-Object { $k, $v = $_ -split '=', 2; $f[$k.Trim()] = $v.Trim() }
$f['VICTORY_SKIP_PIPELINES'] = (Get-Content C:\vi\victory-dath\scripts\rt_off_hashes.txt -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
$f['VICTORY_KEYS_HOLD_MS'] = '1000'
$t1 = @{}
if (Test-Path C:\vi\runs\vt-T1\env.txt) {
  $raw = Get-Content C:\vi\runs\vt-T1\env.txt -Raw
  foreach ($kv in ($raw.Trim() -split ' (?=VICTORY_)')) { $k, $v = $kv -split '=', 2; $t1[$k.Trim([char]0xFEFF).Trim()] = $v }
  $t1['VICTORY_KEYS_HOLD_MS'] = '1000'
}
$runs = [ordered]@{
  'MOVEF' = @{ exe = 'C:\vi\victory-build-dath7\diag\victory.exe'; env = $f; dir = 'C:\vi\victory' }
  'MOVET' = @{ exe = 'C:\vi\victory-build-tn2\diag\victory.exe'; env = $t1; dir = 'C:\vi\victory-tn2' }
}
foreach ($name in $runs.Keys) {
  $r = $runs[$name]
  if (-not (Test-Path $r.exe) -or $r.env.Count -eq 0) { "$name skipped" | Out-File -Append -Encoding utf8 C:\vi\runs\g10-summary.txt; continue }
  while (Get-Process victory -ErrorAction SilentlyContinue) { Start-Sleep 5 }
  Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  & C:\vi\runs\victory-test.ps1 -Name $name -Seconds 720 -Exe $r.exe -Env $r.env -Keys $keyList -Frames '600,1200,1800,2400,3000,3600,4200,4800' -Extra @('--console', 'series-s') -WorkDir $r.dir
  "$name done $(Get-Content "C:\vi\runs\vt-$name\memory.csv" -Tail 1)" | Out-File -Append -Encoding utf8 C:\vi\runs\g10-summary.txt
}

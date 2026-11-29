# Batch 6: G3 with the working set pinned (9 GB hard minimum) against G3 as it is.
param([int]$Seconds = 301, [string[]]$Only = @('P', 'G4'))
$diag = 'C:\vi\victory-build-q\victory.exe'
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1' }
foreach ($k in 'P', 'G4') {
  if ($Only -notcontains $k) { continue }
  if ($k -eq 'P') {
    Start-Process powershell -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'C:\vi\runs\pin-ws.ps1', '-MinGB', '9', '-MaxGB', '14', '-Log', 'C:\vi\runs\pin-ws.log')
  }
  & 'C:\vi\runs\variant-run.ps1' -Name "b6$k" -Exe $diag -Set $g.Clone() -Seconds $Seconds
}
Write-Output 'batch6 done'

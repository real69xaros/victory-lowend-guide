# Batch 12: parallel preparing on the current -Fast set (CH + frame generation): wide refresh, + wide back, + parallel texture refresh; control.
param([int]$Seconds = 301, [string[]]$Only = @('WR', 'WB', 'WP', 'F2'))
$f = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1' }
$variants = [ordered]@{
  WR = $f.Clone() + @{ VICTORY_WIDE_REFRESH = '1' }
  WB = $f.Clone() + @{ VICTORY_WIDE_REFRESH = '1'; VICTORY_WIDE_BACK = '1' }
  WP = $f.Clone() + @{ VICTORY_WIDE_REFRESH = '1'; VICTORY_PARALLEL_REFRESH = '1' }
  F2 = $f.Clone()
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b12$v" -Exe 'C:\vi\victory-build-q\victory.exe' -Set $variants[$v] -Seconds $Seconds
}
Write-Output 'batch12 done'

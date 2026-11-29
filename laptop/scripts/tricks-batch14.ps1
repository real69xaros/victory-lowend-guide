# Batch 14: PV again (Primary ShadeVerify + SpatialFilter skipped) and a matched control right after it.
param([int]$Seconds = 301, [string[]]$Only = @('PV2', 'C6'))
$f = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1' }
$base = (Get-Content 'C:\vi\victory-dath\scripts\rt_off_hashes.txt' -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
$variants = [ordered]@{
  PV2 = $f.Clone() + @{ VICTORY_SKIP_PIPELINES = "$base,ba8d7e9186d13c60,27eda70a9b51b1b7" }
  C6  = $f.Clone()
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b14$v" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$v] -Seconds $Seconds
}
Write-Output 'batch14 done'

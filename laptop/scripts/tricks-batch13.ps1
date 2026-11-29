# Batch 13: skip wasted GI work on the current -Fast set: screen-probe BVH traces + ray-request evaluation (rays miss without RT);
# Primary probe ShadeVerify + SpatialFilter.
param([int]$Seconds = 301, [string[]]$Only = @('TR', 'PV'))
$f = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1' }
$base = (Get-Content 'C:\vi\victory-dath\scripts\rt_off_hashes.txt' -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949'
$tr = '0f9382de73901605,306e8053bb5c7b83,3adb6fc86da11a5b,9ac4b1d124bf5473,ca91c1392fd098a4,d5f6125b52723fc9,f22a76fcb967ee59,f76abe011ea678b3,aff1236477734c5c,cb6adcc6da2613ff'
$pv = 'ba8d7e9186d13c60,27eda70a9b51b1b7'
$variants = [ordered]@{
  TR = $f.Clone() + @{ VICTORY_SKIP_PIPELINES = "$base,$tr" }
  PV = $f.Clone() + @{ VICTORY_SKIP_PIPELINES = "$base,$pv" }
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b13$v" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$v] -Seconds $Seconds
}
Write-Output 'batch13 done'

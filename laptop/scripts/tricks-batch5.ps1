# Batch 5: G with 1 MiB small-texture heaps and the VRAM breakdown, then + the title's LOD/cull/shadow settings (Marvisak #3817).
param([int]$Seconds = 301, [string[]]$Only = @('G3', 'LD'))
$diag = 'C:\vi\victory-build-framegen\victory.exe'
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_CARD_ACCOUNTING = '1' }
$variants = [ordered]@{
  G3 = $g.Clone()
  LD = $g.Clone() + @{ VICTORY_LOD_SCALE = '0.35'; VICTORY_SMALL_CULL = '2.5'; VICTORY_VEHICLE_LOD_BIAS = '0.5'; VICTORY_LOW_SHADOWS = '1024' }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b5$k" -Exe $diag -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch5 done'

# Batch 10: GPU-side cuts on the K set (the frame is GPU-bound now): anisotropy 4x, shadow atlas 1024, render scale 0.42.
param([int]$Seconds = 301, [string[]]$Only = @('A4', 'SH', 'RS'))
$k = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1' }
$variants = [ordered]@{
  A4 = $k.Clone() + @{ VICTORY_MAX_ANISO = '4' }
  SH = $k.Clone() + @{ VICTORY_LOW_SHADOWS = '1024' }
  RS = $k.Clone() + @{ VICTORY_RENDER_SCALE = '0.42' }
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b10$v" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$v] -Seconds $Seconds
}
Write-Output 'batch10 done'

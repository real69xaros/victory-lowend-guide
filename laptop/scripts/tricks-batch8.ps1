# Batch 8: finer windows of title memory outside buffers (untested switches): 1 MiB and 256 KiB grids with tails.
param([int]$Seconds = 301, [string[]]$Only = @('W1', 'W2'))
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1' }
$variants = [ordered]@{
  W1 = $g.Clone() + @{ VICTORY_WINDOW_KB = '1024'; VICTORY_WINDOW_TAILS = '1' }
  W2 = $g.Clone() + @{ VICTORY_WINDOW_KB = '256'; VICTORY_WINDOW_TAILS = '1' }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b8$k" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch8 done'

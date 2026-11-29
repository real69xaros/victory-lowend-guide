# Batch 4: G on the best-fit pool (diag), + 40 bvh_skinning skips (VIctory-LITE / Dathinel), and the release build.
param([int]$Seconds = 301, [string[]]$Only = @('G2', 'BV', 'REL'))
$diag = 'C:\vi\victory-build-framegen\victory.exe'
$rel = 'C:\vi\victory-build-q-release\victory.exe'
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1' }
$skips = (Get-Content 'C:\vi\victory-dath\scripts\rt_off_hashes.txt' -Raw).Trim() + ',6f225b641c5b0708,5dc3b25986622949,' + (Get-Content 'C:\vi\runs\bvh-skin-hashes.txt' -Raw).Trim()
$variants = [ordered]@{
  G2  = @{ exe = $diag; set = $g.Clone() }
  BV  = @{ exe = $diag; set = $g.Clone() + @{ VICTORY_SKIP_PIPELINES = $skips } }
  REL = @{ exe = $rel; set = $g.Clone() + @{ VICTORY_SKIP_PIPELINES = $skips } }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b4$k" -Exe $variants[$k].exe -Set $variants[$k].set -Seconds $Seconds
}
Write-Output 'batch4 done'

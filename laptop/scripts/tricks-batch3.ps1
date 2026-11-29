# Batch 3: pow2 small-texture pool + upload guard, then budget 1280, then a faster texture queue.
param([string]$Exe = 'C:\vi\victory-build-framegen\victory.exe', [int]$Seconds = 301,
      [string[]]$Only = @('G', 'GB', 'GS'))
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1' }
$variants = [ordered]@{
  G  = $g.Clone()
  GB = $g.Clone() + @{ VICTORY_TEXTURE_BUDGET_MB = '1280' }
  GS = $g.Clone() + @{ VICTORY_TEXTURE_STAGE_MB = '384'; VICTORY_TEXTURE_STAGE_MS = '250' }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b3$k" -Exe $Exe -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch3 done'

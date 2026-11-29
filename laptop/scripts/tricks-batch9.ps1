# Batch 9: G3 + reads ahead of flights kept on (no 57 ms waits for title buffer copies), against G3.
param([int]$Seconds = 301, [string[]]$Only = @('K', 'G5'))
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1' }
$variants = [ordered]@{
  K  = $g.Clone() + @{ VICTORY_FILL_AHEAD_KEEP = '1' }
  G5 = $g.Clone()
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b9$k" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch9 done'

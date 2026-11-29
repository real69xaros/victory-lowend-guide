# Batch 2 on the build with the near-air cap, SETTLE, NaN froxels, CAS/dehaze and size-class pool.
param([string]$Exe = 'C:\vi\victory-build-framegen\victory.exe', [int]$Seconds = 301,
      [string[]]$Only = @('C2', 'Q', 'QR', 'QW'))
$q = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03' }
$variants = [ordered]@{
  C2 = @{}
  Q  = $q.Clone()
  QR = $q.Clone() + @{ VICTORY_RESIDENCY = '2' }
  QW = $q.Clone() + @{ VICTORY_TEXTURE_NO_WAIT = '0' }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b2$k" -Exe $Exe -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch2 done'

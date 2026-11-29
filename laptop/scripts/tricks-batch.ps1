# Same binary, four 301 s runs: control, small-texture pool, residency priorities, frame generation 2x.
param([string]$Exe = 'C:\vi\victory-build-framegen\victory.exe', [int]$Seconds = 301,
      [string[]]$Only = @('C', 'S', 'R', 'F'))
$variants = [ordered]@{
  C = @{}
  S = @{ VICTORY_SMALL_TEXTURES = '1' }
  R = @{ VICTORY_RESIDENCY = '1' }
  F = @{ VICTORY_VI_FRAMEGEN = '1'; VICTORY_VI_FRAMEGEN_X = '2' }
}
foreach ($k in $variants.Keys) {
  if ($Only -notcontains $k) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "trick$k" -Exe $Exe -Set $variants[$k] -Seconds $Seconds
}
Write-Output 'batch done'

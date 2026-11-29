# Batch 11: our own card passes on the K set: batched send-and-hash, then + hash cut to the title buffer + wide hash; K again.
param([int]$Seconds = 301, [string[]]$Only = @('CB', 'CH', 'K2'))
$k = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1' }
$variants = [ordered]@{
  CB = $k.Clone() + @{ VICTORY_CARD_SYNC_BATCH = '1' }
  CH = $k.Clone() + @{ VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1' }
  K2 = $k.Clone()
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "b11$v" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$v] -Seconds $Seconds
}
Write-Output 'batch11 done'

# Walking test (W held 420-700 s, a turn every 10 s) on the current -Fast set: as is, and with streamed-out textures kept 8 s.
param([string[]]$Only = @('MV0', 'MVK'))
$keys = @('15:Enter','25:Enter','35:Enter','45:Enter','55:Enter','70:Enter','90:Enter','110:Enter')
for ($t = 420; $t -le 700; $t++) { $keys += "${t}:W"; if ($t % 10 -eq 5) { $keys += "${t}.5:L" } }
$keyList = $keys -join ','
$f = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1'; VICTORY_KEYS_HOLD_MS = '1000' }
$variants = [ordered]@{
  MV0 = $f.Clone()
  MVK = $f.Clone() + @{ VICTORY_TEXTURE_KEEP_MS = '8000' }
  MV20 = $f.Clone() + @{ VICTORY_TEXTURE_KEEP_MS = '20000' }
  MLOD = $f.Clone() + @{ VICTORY_TEXTURE_KEEP_MS = '8000'; VICTORY_LOD_SCALE = '0.35'; VICTORY_SMALL_CULL = '2.5'; VICTORY_VEHICLE_LOD_BIAS = '0.5' }
  M540 = $f.Clone() + @{ VICTORY_TEXTURE_KEEP_MS = '8000'; VICTORY_DISPLAY_MODE = '960x540' }
  MLR = $f.Clone() + @{ VICTORY_TEXTURE_KEEP_MS = '8000'; VICTORY_LIGHT_REFRESH = '1' }
}
foreach ($v in $variants.Keys) {
  if ($Only -notcontains $v) { continue }
  & 'C:\vi\runs\variant-run.ps1' -Name "mv$v" -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $variants[$v] -Seconds 720 -Keys $keyList -Frames '3000,3600,4200,4800'
}
Write-Output 'move batch done'

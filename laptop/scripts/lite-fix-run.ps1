# Current -Fast set on the build with LITE's placed-view normalisation and the raw view clamp.
$s = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_SYNC_BATCH = '1'; VICTORY_CARD_HASH_LEN = '1'; VICTORY_CARD_HASH_WIDE = '1' }
& 'C:\vi\runs\variant-run.ps1' -Name 'liteFix' -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $s -Seconds 301

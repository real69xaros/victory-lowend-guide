# One profiling run: K set + card time per pipeline (VICTORY_CARD_METER_PIPELINES=1).
$k = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_FILL_AHEAD_KEEP = '1'; VICTORY_CARD_METER_PIPELINES = '1' }
& 'C:\vi\runs\variant-run.ps1' -Name 'meterK' -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $k -Seconds 241

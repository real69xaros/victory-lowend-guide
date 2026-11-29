# Batch 7: G + Mskh list-upload pool (with its profile line).
param([int]$Seconds = 301)
$g = @{ VICTORY_SMALL_TEXTURES = '1'; VICTORY_AMBIENT_SETTLE = '250,3'; VICTORY_SHARPEN = '0.5'; VICTORY_DEHAZE = '0.03'; VICTORY_UPLOAD_GUARD = '1'; VICTORY_LIST_UPLOAD_POOL = '1'; VICTORY_LIST_UPLOAD_PROFILE = '1' }
& 'C:\vi\runs\variant-run.ps1' -Name 'b7U' -Exe 'C:\vi\victory-build-framegen\victory.exe' -Set $g -Seconds $Seconds
Write-Output 'batch7 done'

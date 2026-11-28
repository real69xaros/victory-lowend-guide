# One timed VIctory test run (use a diagnostics build for frame captures), from the
# user's save in the shared folders. Memory is sampled from Windows' GPU counters.
#   -Name   run folder under C:\vi\runs\vt-<Name>
#   -Env    extra environment, e.g. @{ VICTORY_LATE_WAIT = '3' }
param(
  [string]$Name = 'test',
  [int]$Seconds = 480,
  [string]$Keys = '15:Enter,25:Enter,35:Enter,45:Enter,55:Enter,70:Enter,90:Enter,110:Enter',
  [string]$Frames = '60,200,400,600,900,1200,1500,1800,2100,2400,2700,3000',
  [hashtable]$Env = @{},
  [string]$Exe = 'C:\vi\victory\target\diag\victory.exe',
  [string[]]$Extra = @(),
  [string]$WorkDir = 'C:\vi\victory',
  [string]$Game = 'D:\Games\xbox-dump\game_scarlett_master.exe',
  [string]$RunsDir = 'C:\vi\runs'
)
$Out = Join-Path $RunsDir "vt-$Name"
if (Test-Path -LiteralPath $Out) { throw "Run already exists: $Out. Use a new -Name." }
New-Item -ItemType Directory -Force "$Out\frames" -ErrorAction Stop | Out-Null
$env:VICTORY_CACHE_DIR = 'C:\vi\victory-cache'
$env:VICTORY_DATA_DIR = 'C:\vi\victory-data'
$env:VICTORY_DISPLAY_MODE = '1280x720'
$env:VICTORY_KEYS = $Keys
$env:VICTORY_CAPTURE = "$Out\frames"
$env:VICTORY_CAPTURE_FRAMES = $Frames
$env:NO_COLOR = '1'
foreach ($k in $Env.Keys) { Set-Item "Env:$k" $Env[$k] }
($Env.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ' | Out-File -Encoding utf8 "$Out\env.txt"
$p = Start-Process -FilePath $Exe -ArgumentList (@('run', "`"$game`"", '--execute') + $Extra) -WorkingDirectory $WorkDir -RedirectStandardOutput "$Out\stdout.txt" -RedirectStandardError "$Out\log.txt" -PassThru
$t0 = Get-Date
"t,private_mb,dedicated_mb,shared_mb" | Out-File -Encoding utf8 "$Out\memory.csv"
while (-not $p.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
  Start-Sleep -Seconds 5
  try {
    $pr = (Get-Process -Id $p.Id).PrivateMemorySize64 / 1MB
    $c = (Get-Counter "\GPU Process Memory(pid_$($p.Id)*)\Dedicated Usage","\GPU Process Memory(pid_$($p.Id)*)\Shared Usage" -ErrorAction Stop).CounterSamples
    $d = ($c | Where-Object Path -like '*dedicated*' | Measure-Object CookedValue -Sum).Sum / 1MB
    $s = ($c | Where-Object Path -like '*shared*' | Measure-Object CookedValue -Sum).Sum / 1MB
    "{0:F0},{1:F0},{2:F0},{3:F0}" -f ((Get-Date) - $t0).TotalSeconds, $pr, $d, $s | Out-File -Append -Encoding utf8 "$Out\memory.csv"
  } catch {}
}
$ended = if ($p.HasExited) { "exited $($p.ExitCode)" } else { Stop-Process -Id $p.Id -Force; 'stopped by the script' }
"end: $ended after $([int]((Get-Date) - $t0).TotalSeconds) s" | Out-File -Append -Encoding utf8 "$Out\memory.csv"

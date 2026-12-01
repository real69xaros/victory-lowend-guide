# "Pre-build shaders": translates every shader of the game into the shader cache before the first play, so
# the game does not stall translating them while you play. Run by the launcher in a window of its own.
# It uses the launcher's saved settings (the same switches PLAY uses), so the game finds what it builds.
# Needed once, and again only when an engine update changes the shader translator.
param([switch]$Auto)
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Switches.ps1')
. (Join-Path $PSScriptRoot 'Config.ps1')
. (Join-Path $PSScriptRoot 'Agility.ps1')
function Fail($t) { Write-Host ''; Write-Host "STOPPED: $t" -ForegroundColor Red; if (-not $Auto) { Write-Host 'Press Enter to close.'; [void](Read-Host) }; exit 1 }

Write-Host 'VIctory Launcher - pre-build the shader cache (made by Real_Xaros)' -ForegroundColor Cyan
$cfg = Read-Config
if (Get-Process victory -ErrorAction SilentlyContinue) { Fail 'The game is running: close it first.' }
if (-not $cfg.paths.engine -or -not (Test-Path -LiteralPath $cfg.paths.engine)) { Fail 'No engine (victory.exe): set it on the Paths page, or press Set up my PC.' }
if (-not $cfg.paths.game -or -not (Test-Path -LiteralPath $cfg.paths.game)) { Fail 'No game: set game_scarlett_master.exe on the Paths page.' }
$rpf = Join-Path (Split-Path -LiteralPath $cfg.paths.game) 'shaders.rpf'
if (-not (Test-Path -LiteralPath $rpf)) { Fail "shaders.rpf is not beside the game ($rpf)." }
if (-not $cfg.paths.cache) { Fail 'No shader cache folder: set one on the Paths page.' }
if (-not (Test-Path -LiteralPath $cfg.paths.cache)) { New-Item -ItemType Directory -Force $cfg.paths.cache | Out-Null }

try { Write-Host "DirectX 12 runtime: $(Confirm-Agility $cfg.paths.engine)" } catch { Fail "The engine needs Microsoft's DirectX 12 runtime and it could not be fetched: $($_.Exception.Message)" }
$envs = Get-GameEnvironment $cfg
foreach ($k in @($envs.Keys)) { Set-Item -Path "env:$k" -Value "$($envs[$k])" }
# Two threads left for Windows, at least one for the work.
$jobs = [Math]::Max(1, [Environment]::ProcessorCount - 2)

Write-Host "Engine : $($cfg.paths.engine)"
Write-Host "Shaders: $rpf"
Write-Host "Cache  : $($cfg.paths.cache)"
Write-Host "Threads: $jobs of $([Environment]::ProcessorCount)"
Write-Host ''
Write-Host 'Needs the engine from launcher 1.3.6 or later (Updates page: Update and build engine), or the game will not use what this makes.' -ForegroundColor Yellow
Write-Host 'About 6 minutes on a 12-thread laptop (25,000+ shaders), longer on fewer threads; the CPU stays busy. You can close this window to stop; what is done is kept'
Write-Host 'and the next pre-build (or the game) carries on from there.'
Write-Host ''
$start = Get-Date
# --warm all: every shader translated INTO the game's cache (plain translate only checks them and keeps nothing).
# An engine from before launcher 1.3.6 filed them under a key the game never asks for: update it first.
# Started by itself after an engine update (-Auto): below normal priority, so the PC stays usable.
$p = Start-Process -FilePath $cfg.paths.engine -ArgumentList @('translate', ('"{0}"' -f $rpf), '--warm', 'all', '--jobs', "$jobs") -NoNewWindow -PassThru
if ($Auto) { try { $p.PriorityClass = 'BelowNormal' } catch {} }
$p.WaitForExit()
$code = $p.ExitCode
$mins = [int]((Get-Date) - $start).TotalMinutes
Write-Host ''
if ($code -eq 0) { Write-Host "Done in $mins min. The shader cache is ready: press PLAY in the launcher." -ForegroundColor Green }
else { Write-Host "The translator stopped with code $code after $mins min. What it built is kept; the game translates the rest as it meets them." -ForegroundColor Yellow }
if (-not $Auto) { Write-Host 'Press Enter to close.'; [void](Read-Host) }
exit $code

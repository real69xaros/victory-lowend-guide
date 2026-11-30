# "Set up my PC": installs what building the engine needs, gets the source and builds victory.exe.
# Run by the launcher in a window of its own so you can see every step and answer Windows' prompts.
#   1. Git, Rust (rustup) and the Visual Studio C++ build tools, through Windows' own installer (winget),
#      only those that are missing. Visual Studio's installer asks for administrator approval once.
#   2. A git clone of the repository into %LOCALAPPDATA%\VIctoryLauncher\source.
#   3. The engine built from that source and installed as %LOCALAPPDATA%\VIctoryLauncher\engine\victory.exe.
# Nothing prebuilt is downloaded: the engine is compiled on your PC from the public source.
param([string]$Repo = 'real69xaros/victory-lowend-guide', [string]$Branch = 'main')
$ErrorActionPreference = 'Continue'
$home2 = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher'
$source = Join-Path $home2 'source'
$engine = Join-Path $home2 'engine\victory.exe'
function Step($t) { Write-Host ''; Write-Host "== $t" -ForegroundColor Yellow }
function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
  $cargoBin = Join-Path $env:USERPROFILE '.cargo\bin'
  if ((Test-Path $cargoBin) -and ($env:Path -notlike "*$cargoBin*")) { $env:Path += ";$cargoBin" }
}
function Fail($t) { Write-Host ''; Write-Host "STOPPED: $t" -ForegroundColor Red; Write-Host 'Press Enter to close.'; [void](Read-Host); exit 1 }

Write-Host 'VIctory Launcher - set up this PC (made by Real_Xaros)' -ForegroundColor Cyan
Write-Host 'This installs Git, Rust and the Visual Studio C++ build tools if they are missing, then builds the engine.'
Write-Host 'About 10 GB of disk and 20-40 minutes in all. You can close this window to stop.'
if ((Get-PSDrive C).Free -lt 12GB) { Write-Host "Warning: only $([int]((Get-PSDrive C).Free / 1GB)) GB free on C:." -ForegroundColor Red }
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  Fail 'winget (App Installer) is missing. Get "App Installer" from the Microsoft Store, or install Git, Rust and the Visual Studio Build Tools by hand.'
}
Refresh-Path

Step '1/5  Git'
if (Get-Command git -ErrorAction SilentlyContinue) { Write-Host 'already installed' }
else { winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements; Refresh-Path }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail 'Git did not install.' }

Step '2/5  Rust'
if (Get-Command cargo -ErrorAction SilentlyContinue) { Write-Host 'already installed' }
else { winget install --id Rustlang.Rustup -e --source winget --accept-package-agreements --accept-source-agreements; Refresh-Path }
if (-not (Get-Command rustup -ErrorAction SilentlyContinue)) { Fail 'Rust (rustup) did not install.' }
& rustup default stable-x86_64-pc-windows-msvc 2>&1 | Out-Host

Step '3/5  Visual Studio C++ build tools'
$vs = Get-ChildItem 'C:\Program Files*\Microsoft Visual Studio\*\*\VC\Auxiliary\Build\vcvars64.bat' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($vs) { Write-Host 'already installed' }
else {
  Write-Host 'Windows will ask for administrator approval. This download is large (2-6 GB) and takes a while.'
  winget install --id Microsoft.VisualStudio.2022.BuildTools -e --source winget --accept-package-agreements --accept-source-agreements `
    --override '--wait --passive --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
  $vs = Get-ChildItem 'C:\Program Files*\Microsoft Visual Studio\*\*\VC\Auxiliary\Build\vcvars64.bat' -ErrorAction SilentlyContinue | Select-Object -First 1
}
if (-not $vs) { Fail 'The Visual Studio C++ build tools did not install (vcvars64.bat not found).' }

Step '4/5  Source'
if (Test-Path (Join-Path $source '.git')) {
  Write-Host 'already there: updating'
  & git -C $source pull --ff-only 2>&1 | Out-Host
} else {
  New-Item -ItemType Directory -Force $home2 | Out-Null
  & git clone --branch $Branch "https://github.com/$Repo.git" $source 2>&1 | Out-Host
  if (-not (Test-Path (Join-Path $source 'Cargo.toml'))) { Fail 'The clone did not finish.' }
}

Step '5/5  Engine (the first build takes 10-20 minutes)'
& (Join-Path $PSScriptRoot 'Build-Engine.ps1') -Source $source -Engine $engine -BuildProfile release -Branch $Branch -NoPull | Out-Host
if (-not (Test-Path $engine)) { Fail 'The engine build failed: scroll up for the first error.' }

Write-Host ''
Write-Host "Done. Engine: $engine" -ForegroundColor Green
Write-Host 'Back in the launcher: set your game on the Paths page (if it is not found) and press PLAY.'
Write-Host 'Press Enter to close.'
[void](Read-Host)
exit 0

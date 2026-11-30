# Pulls the source tree and builds the engine, then installs it beside the old one (kept as victory-prev.exe).
# Run by the launcher in a process of its own; everything it prints goes to the build log the Updates page shows.
param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$Engine,
      [ValidateSet('diag', 'release')][string]$BuildProfile = 'diag', [string]$Branch = 'main', [switch]$NoPull)
$ErrorActionPreference = 'Continue'
function Say($t) { Write-Output "$(Get-Date -Format HH:mm:ss)  $t" }
if (Get-Process victory -ErrorAction SilentlyContinue) { Say 'The game is running: close it first.'; exit 2 }
if (-not (Test-Path (Join-Path $Source 'Cargo.toml'))) { Say "No source tree at $Source (Cargo.toml missing)."; exit 2 }
if (-not $NoPull) {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Say 'git is not installed: cannot pull.'; exit 2 }
  Say "Pulling $Branch ..."
  $dirty = & git -C $Source status --porcelain --untracked-files=no
  if ($dirty) { Say 'Your source tree has local changes: pull skipped, building what is there.' }
  else {
    & git -C $Source fetch origin $Branch 2>&1 | ForEach-Object { "  $_" }
    & git -C $Source merge --ff-only "origin/$Branch" 2>&1 | ForEach-Object { "  $_" }
    if ($LASTEXITCODE) { Say 'Pull failed (history diverged?). Building what is there.' }
  }
}
Say "At $(& git -C $Source log -1 --format='%h %s' 2>$null)"
# The Visual Studio C++ build tools' environment (Rust's MSVC target needs the linker and the Windows SDK).
$vs = @(Get-ChildItem 'C:\Program Files*\Microsoft Visual Studio\*\*\VC\Auxiliary\Build\vcvars64.bat' -ErrorAction SilentlyContinue | Select-Object -First 1)
if (-not $vs) { Say 'Visual Studio C++ build tools not found (vcvars64.bat). Install "Desktop development with C++".'; exit 2 }
cmd.exe /d /c ('call "' + $vs[0].FullName + '" >nul && set') | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') } }
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) { Say 'Rust (cargo) is not installed: see https://rustup.rs'; exit 2 }
$target = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\target'
$env:CARGO_TARGET_DIR = $target
Set-Location $Source
$t = Get-Date
Say "Building ($BuildProfile) ... the first build takes 10-20 minutes, later ones about a minute."
if ($BuildProfile -eq 'diag') { cargo build --locked --profile diag -p victory --features diagnostics 2>&1 | ForEach-Object { "  $_" } }
else { cargo build --locked --release -p victory 2>&1 | ForEach-Object { "  $_" } }
if ($LASTEXITCODE) { Say 'BUILD FAILED. The installed engine was not touched.'; exit 1 }
Say "Built in $([int]((Get-Date) - $t).TotalMinutes) min."
$out = Join-Path $target "$(if ($BuildProfile -eq 'diag') { 'diag' } else { 'release' })\victory.exe"
$dir = Split-Path $Engine
New-Item -ItemType Directory -Force $dir | Out-Null
if (Test-Path -LiteralPath $Engine) { Copy-Item -LiteralPath $Engine -Destination (Join-Path $dir 'victory-prev.exe') -Force; Say 'Previous engine kept as victory-prev.exe.' }
Copy-Item -LiteralPath $out -Destination $Engine -Force
$pdb = [IO.Path]::ChangeExtension($out, 'pdb')
if (Test-Path -LiteralPath $pdb) { Copy-Item -LiteralPath $pdb -Destination ([IO.Path]::ChangeExtension($Engine, 'pdb')) -Force }
Say "INSTALLED $Engine"
# Microsoft's DirectX 12 runtime beside the engine (lib\Agility.ps1): the engine does not start without it.
try { . (Join-Path $PSScriptRoot 'Agility.ps1'); Say "DirectX 12 Agility runtime: $(Install-Agility (Split-Path $Engine))" }
catch { Say "DirectX 12 Agility runtime not installed yet: $($_.Exception.Message). The launcher tries again before the next start." }
Say 'If the shader translator or the build kind (release / diag) changed, press Pre-build shaders once (Play page).'
exit 0

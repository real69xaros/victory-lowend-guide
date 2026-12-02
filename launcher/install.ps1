# VIctory Launcher installer (made by Real_Xaros).
#
# From the web, in PowerShell:
#   irm https://raw.githubusercontent.com/real69xaros/victory-lowend-guide/main/launcher/install.ps1 | iex
# From a downloaded copy: double-click Install.cmd in the launcher folder.
#
# What it does: copies the launcher's scripts (text files only, no programs) to
# %LOCALAPPDATA%\VIctoryLauncher\app, makes a Desktop and a Start Menu shortcut, and starts it.
# No administrator rights; nothing outside your user folders is touched. To remove it: delete that folder
# and the two shortcuts.
param([switch]$Local, [switch]$NoStart, [string]$Repo = 'real69xaros/victory-lowend-guide', [string]$Branch = 'main')
$ErrorActionPreference = 'Stop'
$files = @('VIctoryLauncher.ps1', 'Launch VIctory.cmd', 'Install.cmd', 'install.ps1', 'README.md', 'VERSION', 'CHANGELOG.md', 'files.txt', 'ui/Main.xaml',
  'lib/Switches.ps1', 'lib/Config.ps1', 'lib/Engine.ps1', 'lib/Update.ps1', 'lib/System.ps1', 'lib/Build-Engine.ps1', 'lib/Setup-PC.ps1',
  'lib/Prebuild-Shaders.ps1', 'lib/Agility.ps1', 'lib/Uninstall.ps1', 'data/rt_off_hashes.txt', 'data/game-files-1.0.2.1.txt')
$dest = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\app'

Write-Host ''
Write-Host '  VIctory Launcher  -  made by Real_Xaros' -ForegroundColor Yellow
Write-Host "  installing to $dest" -ForegroundColor Gray
Write-Host ''

$tmp = Join-Path $env:TEMP "victory-launcher-install-$(Get-Random)"
New-Item -ItemType Directory -Force $tmp | Out-Null
try {
  if ($Local) {
    $src = $PSScriptRoot
    foreach ($f in $files) {
      $to = Join-Path $tmp $f; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
      Copy-Item -LiteralPath (Join-Path $src $f) -Destination $to
    }
  } else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    # The published file list, if there is one (newer versions may add files).
    try {
      $list = (Invoke-WebRequest -Uri "https://raw.githubusercontent.com/$Repo/$Branch/launcher/files.txt" -UseBasicParsing -Headers @{ 'User-Agent' = 'VIctoryLauncher' } -TimeoutSec 30).Content
      $remote = @($list -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
      if ($remote.Count -ge 5 -and -not ($remote | Where-Object { $_ -match '\.\.|^[\\/]|:' })) { $files = $remote }
    } catch {}
    foreach ($f in $files) {
      $to = Join-Path $tmp $f; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
      $url = "https://raw.githubusercontent.com/$Repo/$Branch/launcher/" + ($f -replace ' ', '%20')
      Write-Host "  getting $f"
      Invoke-WebRequest -Uri $url -OutFile $to -UseBasicParsing -Headers @{ 'User-Agent' = 'VIctoryLauncher' } -TimeoutSec 60
    }
  }
  # Only once every file arrived: replace the installed copy (settings and logs live elsewhere and stay).
  New-Item -ItemType Directory -Force $dest | Out-Null
  foreach ($f in $files) {
    $to = Join-Path $dest $f; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
    Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination $to -Force
  }
} finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }

# Shortcuts: PowerShell with no console window, the launcher script, a game-controller icon.
$shell = New-Object -ComObject WScript.Shell
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$script = Join-Path $dest 'VIctoryLauncher.ps1'
foreach ($lnk in @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'VIctory Launcher.lnk'),
                   (Join-Path ([Environment]::GetFolderPath('Programs')) 'VIctory Launcher.lnk'))) {
  $s = $shell.CreateShortcut($lnk)
  $s.TargetPath = $ps
  $s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
  $s.WorkingDirectory = $dest
  $s.IconLocation = (Join-Path $env:SystemRoot 'System32\joy.cpl') + ',0'
  $s.Description = 'VIctory Launcher - made by Real_Xaros'
  $s.WindowStyle = 7
  $s.Save()
}
# An uninstall entry in the Start Menu (a visible window that asks first).
$u = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Programs')) 'Uninstall VIctory Launcher.lnk'))
$u.TargetPath = $ps
$u.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $dest 'lib\Uninstall.ps1')`""
$u.WorkingDirectory = $env:TEMP
$u.Description = 'Uninstall the VIctory Launcher'
$u.Save()
Write-Host ''
Write-Host '  Done. "VIctory Launcher" is on your Desktop and in the Start Menu.' -ForegroundColor Green
Write-Host '  First start: check the Paths page (your game, the engine, saves).' -ForegroundColor Gray
Write-Host ''
if (-not $NoStart) { Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`"" -WorkingDirectory $dest }

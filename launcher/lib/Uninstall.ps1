# Uninstalls the VIctory Launcher: its shortcuts and what it put under %LOCALAPPDATA%\VIctoryLauncher.
# Your game, your saves outside that folder and Windows' own programs are not touched.
# (Do not delete powershell.exe: the shortcuts start the launcher with Windows' own PowerShell.)
$ErrorActionPreference = 'Continue'
$home2 = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher'
Write-Host 'VIctory Launcher - uninstall (made by Real_Xaros)' -ForegroundColor Cyan
Write-Host ''
Write-Host "Removes the Desktop and Start Menu shortcuts and the launcher's folder:"
Write-Host "  $home2"
Write-Host '  (the launcher, its settings and logs, and the engine, source and shader cache it built)'
Write-Host 'Your game and Windows are not touched.'
Write-Host ''
if (Get-Process victory -ErrorAction SilentlyContinue) { Write-Host 'Close the game first, then run this again.' -ForegroundColor Red; [void](Read-Host 'Press Enter to close'); exit 1 }
# Saves kept inside the launcher's folder would go with it: said first.
try {
  $set = Get-Content -LiteralPath (Join-Path $home2 'settings.json') -Raw | ConvertFrom-Json
  if ($set.paths.data -and "$($set.paths.data)".StartsWith($home2, [StringComparison]::OrdinalIgnoreCase)) {
    Write-Host "Your saves are inside this folder ($($set.paths.data)): copy them somewhere else first if you want to keep them." -ForegroundColor Yellow
  }
} catch {}
$a = Read-Host 'Uninstall now? (y/n)'
if ($a -notmatch '^[yY]') { Write-Host 'Nothing removed.'; Start-Sleep 2; exit 0 }
# The launcher's own window, if it is open.
Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like '*VIctoryLauncher.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
foreach ($lnk in @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'VIctory Launcher.lnk'),
                   (Join-Path ([Environment]::GetFolderPath('Programs')) 'VIctory Launcher.lnk'),
                   (Join-Path ([Environment]::GetFolderPath('Programs')) 'Uninstall VIctory Launcher.lnk'))) {
  if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force; Write-Host "removed $lnk" }
}
# This script runs from inside the folder: it is removed by a short-lived copy of cmd once this window closes.
$cmd = "ping -n 3 127.0.0.1 >nul & rmdir /s /q `"$home2`""
Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $cmd -WindowStyle Hidden
Write-Host ''
Write-Host 'Uninstalled. The folder is removed in a few seconds.' -ForegroundColor Green
Start-Sleep 3
exit 0

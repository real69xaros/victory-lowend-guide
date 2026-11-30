@echo off
rem Installs the VIctory Launcher from this folder: copies it to %LOCALAPPDATA%\VIctoryLauncher\app,
rem makes Desktop and Start Menu shortcuts, and starts it. No administrator rights needed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Local
pause

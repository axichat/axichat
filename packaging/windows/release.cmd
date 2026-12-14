@echo off
setlocal DisableDelayedExpansion
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0release_windows.ps1" %*
exit /b %errorlevel%

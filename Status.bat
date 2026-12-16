@echo off
title PriceLookup Updater - status
set "PLU=%LOCALAPPDATA%\PriceLookup Updater\PriceLookupUpdater.ps1"
if not exist "%PLU%" set "PLU=%~dp0PriceLookupUpdater.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PLU%" -Status
echo.
pause

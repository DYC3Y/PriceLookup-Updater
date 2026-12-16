@echo off
title PriceLookup Updater - uninstall
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PriceLookupUpdater.ps1" -Uninstall
echo.
pause

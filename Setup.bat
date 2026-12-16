@echo off
title PriceLookup Updater - setup
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PriceLookupUpdater.ps1" -Setup
echo.
pause

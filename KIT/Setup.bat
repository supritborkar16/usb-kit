@echo off
rem Downloads or updates the apps on this stick. Needs internet.
setlocal
title My USB Kit - Setup
echo.
echo   This downloads Claude Code, KeePassXC and Python from their official sites
echo   (about 400 MB) and helps you add Firefox Portable.
echo   Close Claude Code, KeePassXC and Python first.
echo.
pause
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0launcher\setup.ps1"
echo.
pause

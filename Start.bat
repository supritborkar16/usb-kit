@echo off
rem My USB Kit: double-click this file. It works from any drive letter.
setlocal
title My USB Kit
set "MENU=%~dp0KIT\launcher\menu.ps1"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%MENU%" (
  echo.
  echo   The KIT folder is missing. It must be next to Start.bat.
  echo   I looked for: "%MENU%"
  echo.
  pause
  exit /b 1
)
if not exist "%PS%" (
  echo.
  echo   Windows PowerShell was not found on this PC, so the menu cannot start.
  echo   You can still open the programs from the KIT\apps folder.
  echo.
  pause
  exit /b 1
)
echo.
echo   Starting My USB Kit...
"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%MENU%"
if errorlevel 1 (
  echo.
  echo   The menu stopped early. If the message above says scripts are blocked,
  echo   this PC does not allow them. You can still use the KIT\apps folder.
  echo.
  pause
)

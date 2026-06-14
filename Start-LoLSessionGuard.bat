@echo off
setlocal
cd /d "%~dp0"

net session >nul 2>&1
if not "%errorlevel%"=="0" (
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0LoLSessionGuard.ps1"
if errorlevel 1 (
  echo.
  echo LoL Session Guard failed to start.
  echo See %%LOCALAPPDATA%%\LoLSessionGuard\runtime.log for details.
  echo.
  pause
)

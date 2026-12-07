@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0japanese_patch.ps1" -Revert
echo.
pause

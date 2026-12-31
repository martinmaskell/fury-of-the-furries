@echo off
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
if errorlevel 1 (echo Build failed.) else (echo Done. Run play.bat to play.)
pause

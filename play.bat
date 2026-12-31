@echo off
if not exist "%~dp0build\FuryOfTheFurries.exe" (
  echo The game has not been built yet. Run rebuild.bat first.
  pause
  exit /b 1
)
start "" "%~dp0build\FuryOfTheFurries.exe"

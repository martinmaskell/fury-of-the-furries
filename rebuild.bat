@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
set result=%errorlevel%
echo.
if %result%==0 (echo Done. Double-click play.bat to play.) else (echo The build failed. The message above says why.)
pause
exit /b %result%

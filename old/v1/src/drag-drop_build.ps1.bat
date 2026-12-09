@echo off
rem Builds WinBoot-Studio.bat: drag src\build.ps1 onto this file, or just double-click it.
rem No administrator rights are needed (the build only writes next to the src folder).
set "WB_BUILD=%~1"
if "%WB_BUILD%"=="" set "WB_BUILD=%~dp0build.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%WB_BUILD%" -NoPause
echo.
pause

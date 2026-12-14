@echo off
rem VRacerMP: builds the release zips, then checks the server zip against the host's upload rules.
rem   export\Resources\Server\VRacerMP-server.zip
rem   export\Resources\Client\VRacerMP-client.zip
rem
rem Double-click it, or run it from a terminal:
rem   build.bat                                  just the zips
rem   build.bat "C:\path\to\BeamMP Server"       also installs on that local test server
setlocal
cd /d "%~dp0"

if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "tools\build.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "tools\build.ps1" -ServerPath "%~1"
)
if errorlevel 1 (
  echo.
  echo Build failed.
  goto finish
)

echo.
where python >nul 2>nul
if errorlevel 1 (
  echo Python not found: skipped the host upload check ^(tools\checkHostRules.py^).
  goto finish
)
python tools\checkHostRules.py
if errorlevel 1 (
  echo.
  echo The host would refuse the server zip: see above.
)

:finish
rem Keep the window open when started by double-click, so the result can be read.
echo %cmdcmdline% | find /i "%~0" >nul
if not errorlevel 1 pause
endlocal

@echo off
setlocal
cd /d "%~dp0"
title APEX Grand Prix
call "%~dp0..\..\Update-APEX.bat"
if errorlevel 1 echo APEX: starting the current local version; Git updates are pending.
rem server.py prefers the saved stable port and falls back to a free port if needed.
set "PORT=0"
set "APEX_PUBLIC_TUNNEL="
set "APEX_SINGLE_INSTANCE=1"

where python.exe >nul 2>&1
if not errorlevel 1 goto use_python
where py.exe >nul 2>&1
if not errorlevel 1 goto use_launcher

echo Python 3 is required to run APEX Grand Prix.
echo Install Python 3 once, then launch this shortcut again.
pause
exit /b 1

:use_python
set "APEX_OPEN_BROWSER=1"
python.exe server.py
set "APEX_EXIT_CODE=%ERRORLEVEL%"
if not "%APEX_EXIT_CODE%"=="0" pause
exit /b %APEX_EXIT_CODE%

:use_launcher
set "APEX_OPEN_BROWSER=1"
py.exe -3 server.py
set "APEX_EXIT_CODE=%ERRORLEVEL%"
if not "%APEX_EXIT_CODE%"=="0" pause
exit /b %APEX_EXIT_CODE%

@echo off
setlocal
call "%~dp0Update-APEX.bat"
if errorlevel 1 echo APEX: starting the current local version; Git updates are pending.
cd /d "%~dp0games\apex-motorsport-manager"
where python.exe >nul 2>&1
if not errorlevel 1 goto use_python
where py.exe >nul 2>&1
if not errorlevel 1 goto use_launcher
echo Python 3 is required. Install Python 3 once, then launch this shortcut again.
pause
exit /b 1
:use_python
start "APEX Motorsport Manager server" python.exe server.py --port 4174
goto open_game
:use_launcher
start "APEX Motorsport Manager server" py.exe -3 server.py --port 4174
:open_game
timeout /t 2 /nobreak >nul
start "" http://127.0.0.1:4174/

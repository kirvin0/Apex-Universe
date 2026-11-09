@echo off
setlocal EnableExtensions DisableDelayedExpansion
git -C "%~dp0." -c alias.apex-setup="!sh tools/git-setup.sh" apex-setup
set "APEX_SETUP_EXIT=%ERRORLEVEL%"
if /I not "%~1"=="--quiet" pause
exit /b %APEX_SETUP_EXIT%

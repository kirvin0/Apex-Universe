@echo off
setlocal EnableExtensions DisableDelayedExpansion
git -C "%~dp0." -c alias.apex-update="!sh tools/git-sync.sh --receive-only" apex-update
exit /b %ERRORLEVEL%

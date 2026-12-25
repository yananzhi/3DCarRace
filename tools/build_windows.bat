@echo off
setlocal EnableDelayedExpansion
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_windows.ps1" %*
set "BUILD_EXIT=%ERRORLEVEL%"
if not "%BUILD_EXIT%"=="0" (
  echo [build] Windows export failed, exit code %BUILD_EXIT%.
) else (
  echo [build] Windows export finished.
)
rem Keep the window open when launched by double-click from Explorer.
set "LAUNCH=%cmdcmdline%"
set "LAUNCH=!LAUNCH:"=!"
if /i not "!LAUNCH:%~nx0=!"=="!LAUNCH!" (
  if /i not "!LAUNCH: /c =!"=="!LAUNCH!" pause
)
exit /b %BUILD_EXIT%

@echo off
setlocal
rem WPA Cleanup Kit. Double-click: asks for administrator rights (UAC) and opens the Assistant.
rem "KIT.cmd menu" opens a plain text menu instead (fallback).
rem started from inside the zip: Windows extracts only this file, so the scripts are missing
if not exist "%~dp0script\Assistant.ps1" goto nozip
set "KD=%~dp0"
if not "%KD%"=="%KD: =%" goto spaces
net session >nul 2>&1
if errorlevel 1 (
  if "%~1"=="" (powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs") else (powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%~1' -Verb RunAs")
  exit /b
)
if /i not "%~1"=="menu" (
  start "" /d "%TEMP%" powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0script\Assistant.ps1"
  exit /b
)
cd /d "%~dp0"
:menu
cls
echo.
echo   WPA CLEANUP KIT  -  PC %COMPUTERNAME%
echo   ------------------------------------------------
echo   1  Analyze               (read only)
echo   2  Remove KMS activators (asks before each change)
echo   3  Backup and dry run    (restore point, copies, test on a copy)
echo      ...then WinRE: see GUIDE.html
echo   4  Verify                (after the WinRE cleanup)
echo   5  Final cleanup         (deletes the backups, optionally the kit)
echo   6  Exit
echo.
choice /c 123456 /n /m "  Choice: "
if errorlevel 6 exit /b
if errorlevel 5 set "S=5_finalize" & goto run
if errorlevel 4 set "S=4_verify" & goto run
if errorlevel 3 set "S=3_backup_test" & goto run
if errorlevel 2 set "S=2_remove" & goto run
set "S=1_analyze"
:run
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0script\%S%.ps1"
if "%errorlevel%"=="99" exit /b
echo.
pause
goto menu

:nozip
echo.
echo   The kit files are missing next to KIT.cmd.
echo   If you opened the zip: close it, right-click WPA_kit.zip - Extract All,
echo   extract to C:\  so that C:\WPA_kit\KIT.cmd exists, then run that one.
echo.
pause
exit /b 1

:spaces
echo.
echo   The kit is in a folder whose path contains spaces:
echo   %KD%
echo   Move the WPA_kit folder to the root of a disk, e.g. C:\WPA_kit, and run it from there.
echo.
pause
exit /b 1

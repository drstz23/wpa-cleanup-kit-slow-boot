@echo off
setlocal EnableExtensions
rem WPA Cleanup Kit - removes the 8DEC0AF1-... WPA keys from WinRE (uses only reg and find, both present in WinRE).
rem Usage:  clean.cmd          finds the Windows disk by itself
rem         clean.cmd F:       uses disk F:
rem         clean.cmd TEST     from Windows, on a copy (data\backup\SYSTEM_copy.hiv)
set "GUID=8DEC0AF1-0341-4b93-85CD-72606C2DF94C-"
set "DATA=%~dp0data\"
set "BAK=%~dp0data\backup\"
set "LOG=%~dp0data\reports\winre_log.txt"
set "REGF=%~dp0data\delete_wpa.reg"
set "K=HKLM\WPACLEAN"
set "RESULT=ERROR"
set "BEFORE=?"
set "AFTER=?"
set "PCOK=?"
if not exist "%~dp0data\reports\" mkdir "%~dp0data\reports"
echo ===== %DATE% %TIME% clean.cmd %~1 ===== >> "%LOG%"
echo.
echo  WPA CLEANUP - do not close this window until DONE or ERROR appears
echo.

if not exist "%BAK%WPA_export.reg" (call :err "data\backup\WPA_export.reg is missing: run the backup step first" & goto :end)
if not exist "%BAK%spp_store\" (call :err "data\backup\spp_store is missing" & goto :end)
if not exist "%DATA%pc.txt" (call :err "data\pc.txt is missing" & goto :end)
set "PCNAME="
for /f "tokens=2 delims==" %%a in ('type "%DATA%pc.txt" ^| find "PC="') do set "PCNAME=%%a"

if /i "%~1"=="TEST" (
  copy /y "%BAK%SYSTEM_copy.hiv" "%DATA%SYSTEM_test.hiv" >nul || (call :err "test copy not created" & goto :end)
  set "HIVE=%DATA%SYSTEM_test.hiv"
  echo  TEST mode on a copy
  goto :load
)

set "WIN="
if not "%~1"=="" (
  if exist "%~d1\Windows\System32\config\SYSTEM" (set "WIN=%~d1") else (call :err "there is no Windows on %~d1" & goto :end)
  goto :found
)
if /i not "%SystemDrive%"=="X:" (call :err "this is not WinRE: SystemDrive=%SystemDrive%" & goto :end)
set N=0
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if exist "%%D:\Windows\System32\config\SYSTEM" if exist "%%D:\Windows\System32\spp\store\" (set /a N+=1 & set "WIN=%%D:")
)
if "%N%"=="0" (call :err "no Windows disk found. With BitLocker on, the disk must be unlocked first" & goto :end)
rem several Windows (e.g. an old install on another disk): the kit sits on the Windows in use, so prefer its own disk
if not "%N%"=="1" if exist "%~d0\Windows\System32\config\SYSTEM" (set "WIN=%~d0" & echo  %N% disks with Windows: using %~d0, the disk the kit is on & goto :found)
if not "%N%"=="1" (call :err "found %N% disks with Windows: run again with the letter, e.g. clean.cmd F:" & goto :end)
:found
set "HIVE=%WIN%\Windows\System32\config\SYSTEM"
echo  Windows found on %WIN%   -   kit on %~d0

:load
echo  Opening the registry...
reg load %K% "%HIVE%" >> "%LOG%" 2>&1
if errorlevel 1 (call :err "reg load failed: nothing was changed" & goto :end)

rem check this is the PC of the backup: computer name in the loaded registry = name in pc.txt
set "CS=1"
for /f "tokens=3" %%a in ('reg query %K%\Select /v Current 2^>nul ^| find "Current"') do set /a CS=%%a
set "REGNAME="
for /f "tokens=3" %%a in ('reg query "%K%\ControlSet00%CS%\Control\ComputerName\ComputerName" /v ComputerName 2^>nul ^| find "ComputerName"') do set "REGNAME=%%a"
echo  PC name in the registry: %REGNAME%   in the backup: %PCNAME%
if /i not "%REGNAME%"=="%PCNAME%" (set "PCOK=NO" & call :err "this disk does not belong to the PC of the backup: nothing changed" & goto :unload)
set "PCOK=YES"

for /f %%C in ('reg query %K% ^| find /c "HKEY_"') do set "BR1=%%C"
for /f %%C in ('reg query %K%\WPA ^| find /i /c "%GUID%"') do set "BEFORE=%%C"
echo  WPA keys to remove: %BEFORE%   (main branches: %BR1%)
if "%BEFORE%"=="0" (set "RESULT=NOTHING" & goto :unload)

echo  Building the list and deleting (a few minutes with 200,000 keys)...
rem list to a file first: "for /f" over a command gets very slow with many lines (time grows with the square)
reg query %K%\WPA | find /i "%GUID%" > "%DATA%wpa_list.txt"
> "%REGF%" (
  echo Windows Registry Editor Version 5.00
  echo.
  for /f "usebackq delims=" %%L in ("%DATA%wpa_list.txt") do echo [-%%L]
)
del "%DATA%wpa_list.txt" >nul 2>&1
reg import "%REGF%" >> "%LOG%" 2>&1
set "IMP=%errorlevel%"

for /f %%C in ('reg query %K%\WPA ^| find /i /c "%GUID%"') do set "AFTER=%%C"
for /f %%C in ('reg query %K% ^| find /c "HKEY_"') do set "BR2=%%C"
echo  Keys left: %AFTER%   (main branches: %BR2%)
if "%IMP%"=="0" if "%AFTER%"=="0" if "%BR1%"=="%BR2%" set "RESULT=DONE"

:unload
reg unload %K% >> "%LOG%" 2>&1
if errorlevel 1 (
  set "RESULT=ERROR"
  echo  WARNING: reg unload failed. Type:  reg unload %K%   and press Enter.
  echo reg unload FAILED >> "%LOG%"
)

:end
echo MODE=%~1 PC=%PCNAME% PCOK=%PCOK% BEFORE=%BEFORE% AFTER=%AFTER% BRANCHES=%BR1%/%BR2% IMPORT=%IMP% RESULT=%RESULT% >> "%LOG%"
echo.
if /i "%~1"=="TEST" (
  echo  ********  TEST ON A COPY: RESULT=%RESULT%, keys %BEFORE% to %AFTER%. The real registry was NOT touched.  ********
  echo.
  exit /b 0
)
if "%RESULT%"=="DONE"    echo  ********  DONE: %BEFORE% keys removed. Type exit and choose Continue.  ********
if "%RESULT%"=="NOTHING" echo  ********  NOTHING TO DO: no keys to remove. Type exit and choose Continue.  ********
if "%RESULT%"=="ERROR"   echo  ********  ERROR: read above, take a photo. Type exit and choose Continue.  ********
echo.
exit /b 0

:err
echo  ERROR: %~1 >> "%LOG%"
echo  ERROR: %~1
exit /b 0

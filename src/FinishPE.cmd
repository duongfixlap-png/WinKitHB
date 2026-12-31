@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Run from WinPE only on the new SSD. No create, format or delete operations.
if /i not "%SystemDrive%"=="X:" goto blocked
reg query HKLM\SYSTEM\CurrentControlSet\Control\MiniNT >nul 2>&1 || goto blocked
set "volOS="
set "volEFI="
set "volRE="
set "duplicate="
for %%L in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
    if exist "%%L:\HB-@CASE@-OS.id" call :remember volOS %%L
    if exist "%%L:\HB-@CASE@-EFI.id" call :remember volEFI %%L
    if exist "%%L:\HB-@CASE@-RE.id" call :remember volRE %%L
)
if defined duplicate goto blocked
if not defined volOS goto blocked
if not defined volEFI goto blocked
if not defined volRE goto blocked
if /i not "%~d0"=="%volOS%:" goto blocked
if "%volOS%"=="%volEFI%" goto blocked
if "%volOS%"=="%volRE%" goto blocked
if "%volEFI%"=="%volRE%" goto blocked
set "win=%volOS%:\Windows"
set "re=%volRE%:\Recovery\WindowsRE"
set "efi=%volEFI%:"
if not exist "%win%\System32\winload.efi" goto blocked
if not exist "%win%\System32\Recovery\Winre.wim" goto blocked
if not exist "%re%\Winre.wim" goto blocked
if not exist "%efi%\EFI\Microsoft\Boot\bootmgfw.efi" goto blocked
echo HB @CASE@
echo Windows %volOS%:   EFI %volEFI%:   Recovery %volRE%:
echo Only proceed with the new SSD and Windows setup medium connected.
set "answer="
set /p "answer=Type BOOT to repair these partitions only: "
if not "%answer%"=="BOOT" goto blocked
"%SystemRoot%\System32\bcdboot.exe" "%win%" /s %efi% /f UEFI || goto failed
if not exist "%efi%\EFI\Boot\bootx64.efi" goto failed
"%SystemRoot%\System32\bcdedit.exe" /store "%efi%\EFI\Microsoft\Boot\BCD" /enum OSLOADER | findstr /i /l "winload.efi" >nul || goto failed
"%win%\System32\reagentc.exe" /setreimage /path "%re%" /target "%win%" || goto failed
call :role %volRE% de94bba4-06d1-4d40-a16a-bfd50179d6ac || goto failed
call :role %volEFI% c12a7328-f81f-11d2-ba4b-00a0c93ec93b || goto failed
echo HB - Boot files ready. Shut down and test the SSD without the setup medium.
exit /b 0
:remember
if defined %1 set "duplicate=yes"
set "%1=%2"
exit /b 0
:role
set "script=X:\HB-@CASE@-%1.txt"
> "%script%" echo select volume %1
>> "%script%" echo set id=%2
>> "%script%" echo detail partition
"%SystemRoot%\System32\diskpart.exe" /s "%script%" > "%script%.log" || exit /b 1
findstr /i /l "%2" "%script%.log" >nul || exit /b 1
exit /b 0
:blocked
echo HB - Cancelled. Must use WinPE with one matching SSD.
exit /b 2
:failed
echo HB - Repair incomplete. Do not format. Inspect the EFI and recovery partitions.
exit /b 1

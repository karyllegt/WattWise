@echo off
setlocal
cd /d "%~dp0windows"

echo ====================================================================
echo                     WattWise Launcher
echo ====================================================================
echo.
echo  Select an option:
echo.
echo  [1] High-Performance Edition with Hardware Hacks (Recommended)
echo  [2] Standard Baseline Edition
echo  [3] Re-compile from Assembly Source Code
echo  [4] Exit
echo.
echo ====================================================================
set /p choice="Enter choice (1-4): "

if "%choice%"=="1" (
    cls
    call "%~dp0windows\run_hacks.bat"
    exit /b 0
)
if "%choice%"=="2" (
    cls
    call "%~dp0windows\run_baseline.bat"
    exit /b 0
)
if "%choice%"=="3" (
    cls
    call "%~dp0windows\build_all.bat"
    exit /b 0
)
if "%choice%"=="4" (
    exit /b 0
)
echo [!] Invalid choice.
pause

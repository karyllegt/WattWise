@echo off
setlocal
cd /d "%~dp0"
echo ====================================================================
echo  WattWise - Automatic Portable Toolchain Setup
echo ====================================================================
echo.
echo [*] Checking and setting up portable NASM and GCC...
echo [*] No administrator permissions or manual configuration required.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup_tools.ps1"
echo.
pause

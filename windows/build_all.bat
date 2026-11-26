@echo off
setlocal
cd /d "%~dp0"
echo ====================================================================
echo  Building Both WattWise Editions (Baseline + CPU Hacks)
echo ====================================================================
echo.
echo [1/2] Building Baseline Edition (wattwise.exe)...
call "%~dp0build.bat"
echo.
echo [2/2] Building High-Performance Edition (wattwise_with_hacks.exe)...
call "%~dp0build_hacks.bat"
echo.
echo ====================================================================
echo  ALL EDITIONS BUILT SUCCESSFULLY!
echo ====================================================================
echo.
pause

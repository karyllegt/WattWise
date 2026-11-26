@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ====================================================================
echo  WattWise (Hardware Hacks Edition) - Smart Build Script
echo ====================================================================
echo.

:: 1. Search for NASM
where nasm >nul 2>nul
if %ERRORLEVEL% equ 0 goto nasm_ok

:: Check common school lab paths & local tools
if exist "C:\Program Files\NASM\nasm.exe" set "PATH=C:\Program Files\NASM;!PATH!" & goto nasm_ok
if exist "C:\Program Files (x86)\NASM\nasm.exe" set "PATH=C:\Program Files (x86)\NASM;!PATH!" & goto nasm_ok
if exist "%LOCALAPPDATA%\bin\NASM\nasm.exe" set "PATH=%LOCALAPPDATA%\bin\NASM;!PATH!" & goto nasm_ok
if exist "%USERPROFILE%\AppData\Local\bin\NASM\nasm.exe" set "PATH=%USERPROFILE%\AppData\Local\bin\NASM;!PATH!" & goto nasm_ok
for /d %%D in ("%~dp0tools\nasm*") do if exist "%%D\nasm.exe" set "PATH=%%D;!PATH!" & goto nasm_ok

:: If not found, run automatic downloader
echo [!] NASM not found in PATH or standard directories.
echo [*] Launching automated portable tool setup...
call "%~dp0setup_tools.bat"
for /d %%D in ("%~dp0tools\nasm*") do if exist "%%D\nasm.exe" set "PATH=%%D;!PATH!" & goto nasm_ok

where nasm >nul 2>nul
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Could not find or download NASM.
    echo If this computer has no internet access, please use the pre-compiled 'wattwise_with_hacks.exe'.
    pause
    exit /b 1
)

:nasm_ok
echo [+] NASM Assembler located.

:: 2. Search for GCC
where gcc >nul 2>nul
if %ERRORLEVEL% equ 0 goto gcc_ok

:: Check common school lab paths & local tools
if exist "C:\msys64\ucrt64\bin\gcc.exe" set "PATH=C:\msys64\ucrt64\bin;!PATH!" & goto gcc_ok
if exist "C:\msys64\mingw64\bin\gcc.exe" set "PATH=C:\msys64\mingw64\bin;!PATH!" & goto gcc_ok
if exist "C:\MinGW\bin\gcc.exe" set "PATH=C:\MinGW\bin;!PATH!" & goto gcc_ok
if exist "C:\mingw64\bin\gcc.exe" set "PATH=C:\mingw64\bin;!PATH!" & goto gcc_ok
if exist "C:\TDM-GCC-64\bin\gcc.exe" set "PATH=C:\TDM-GCC-64\bin;!PATH!" & goto gcc_ok
if exist "C:\CodeBlocks\MinGW\bin\gcc.exe" set "PATH=C:\CodeBlocks\MinGW\bin;!PATH!" & goto gcc_ok
if exist "%USERPROFILE%\winlibs\bin\gcc.exe" set "PATH=%USERPROFILE%\winlibs\bin;!PATH!" & goto gcc_ok
if exist "%~dp0tools\w64devkit\bin\gcc.exe" set "PATH=%~dp0tools\w64devkit\bin;!PATH!" & goto gcc_ok
for /d %%D in ("%~dp0tools\*mingw*") do if exist "%%D\bin\gcc.exe" set "PATH=%%D\bin;!PATH!" & goto gcc_ok

:: If not found, run automatic downloader
echo [!] GCC not found in PATH or standard directories.
echo [*] Launching automated portable tool setup...
call "%~dp0setup_tools.bat"
if exist "%~dp0tools\w64devkit\bin\gcc.exe" set "PATH=%~dp0tools\w64devkit\bin;!PATH!" & goto gcc_ok
for /d %%D in ("%~dp0tools\*mingw*") do if exist "%%D\bin\gcc.exe" set "PATH=%%D\bin;!PATH!" & goto gcc_ok

where gcc >nul 2>nul
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Could not find or download GCC.
    echo If this computer has no internet access, please use the pre-compiled 'wattwise_with_hacks.exe'.
    pause
    exit /b 1
)

:gcc_ok
echo [+] GCC Linker located.
echo.

:: 3. Assemble wattwise_with_hacks.asm
echo [*] Assembling wattwise_with_hacks.asm to win64 object file...
nasm -f win64 wattwise_with_hacks.asm -o wattwise_with_hacks.obj
if %ERRORLEVEL% neq 0 (
    echo [ERROR] NASM assembly failed!
    pause
    exit /b 1
)
echo [+] Assembly successful: wattwise_with_hacks.obj created.

:: 4. Link with GCC
echo [*] Linking with GCC...
gcc -m64 wattwise_with_hacks.obj -o wattwise_with_hacks.exe
if %ERRORLEVEL% neq 0 (
    echo [ERROR] GCC linking failed!
    pause
    exit /b 1
)
echo [+] Linking successful: wattwise_with_hacks.exe created!
echo.
echo ====================================================================
echo  [SUCCESS] Build complete! Run 'wattwise_with_hacks.exe' or 'run_hacks.bat'.
echo ====================================================================
echo.

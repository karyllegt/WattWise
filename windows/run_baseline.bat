@echo off
setlocal
cd /d "%~dp0"

:: Check if file exists but is corrupted/truncated (< 10 KB)
if exist wattwise.exe (
    for %%F in (wattwise.exe) do (
        if %%~zF LSS 10000 (
            echo [!] Detected corrupted or incomplete executable. Rebuilding...
            del wattwise.exe
        )
    )
)

if not exist wattwise.exe (
    echo [*] wattwise.exe not found. Building now...
    call "%~dp0build.bat"
)

if exist wattwise.exe (
    cls
    "%~dp0wattwise.exe"
) else (
    echo [ERROR] Unable to build or locate wattwise.exe.
    pause
)

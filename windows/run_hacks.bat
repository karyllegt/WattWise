@echo off
setlocal
cd /d "%~dp0"

:: Check if file exists but is corrupted/truncated (< 10 KB)
if exist wattwise_with_hacks.exe (
    for %%F in (wattwise_with_hacks.exe) do (
        if %%~zF LSS 10000 (
            echo [!] Detected corrupted or incomplete executable. Rebuilding...
            del wattwise_with_hacks.exe
        )
    )
)

if not exist wattwise_with_hacks.exe (
    echo [*] wattwise_with_hacks.exe not found. Building now...
    call "%~dp0build_hacks.bat"
)

if exist wattwise_with_hacks.exe (
    cls
    "%~dp0wattwise_with_hacks.exe"
) else (
    echo [ERROR] Unable to build or locate wattwise_with_hacks.exe.
    pause
)

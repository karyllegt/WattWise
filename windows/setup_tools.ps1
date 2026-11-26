# WattWise Portable Tools Downloader
# Downloads and extracts portable NASM and MinGW GCC into the local 'tools' directory.
# No administrator privileges required.

$toolsDir = Join-Path $PSScriptRoot "tools"
if (-not (Test-Path $toolsDir)) {
    New-Item -ItemType Directory -Path $toolsDir | Out-Null
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "  WattWise Automatic Toolchain Setup (Zero-Admin Portable Mode)     " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Setup NASM
$nasmFound = $false
$nasmExe = Get-Command nasm -ErrorAction SilentlyContinue
if ($nasmExe) {
    Write-Host "[+] NASM already installed on system: $($nasmExe.Source)" -ForegroundColor Green
    $nasmFound = $true
} else {
    $localNasm = Get-ChildItem -Path $toolsDir -Filter "nasm.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($localNasm) {
        Write-Host "[+] Local portable NASM found: $($localNasm.FullName)" -ForegroundColor Green
        $nasmFound = $true
    }
}

if (-not $nasmFound) {
    Write-Host "[*] Downloading portable NASM (x86-64)..." -ForegroundColor Yellow
    $nasmZip = Join-Path $toolsDir "nasm.zip"
    $nasmUrl = "https://github.com/netwide-assembler/nasm/releases/download/nasm-2.16.03/nasm-2.16.03-win64.zip"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $nasmUrl -OutFile $nasmZip -UseBasicParsing
        Write-Host "[+] Extracting NASM..." -ForegroundColor Yellow
        Expand-Archive -Path $nasmZip -DestinationPath $toolsDir -Force
        Remove-Item $nasmZip -Force -ErrorAction SilentlyContinue
        Write-Host "[+] Portable NASM ready!" -ForegroundColor Green
    } catch {
        Write-Host "[!] Could not download from GitHub. Trying official mirror..." -ForegroundColor Yellow
        try {
            $mirrorUrl = "https://www.nasm.us/pub/nasm/releasebuilds/2.16.03/win64/nasm-2.16.03-win64.zip"
            Invoke-WebRequest -Uri $mirrorUrl -OutFile $nasmZip -UseBasicParsing
            Expand-Archive -Path $nasmZip -DestinationPath $toolsDir -Force
            Remove-Item $nasmZip -Force -ErrorAction SilentlyContinue
            Write-Host "[+] Portable NASM ready!" -ForegroundColor Green
        } catch {
            Write-Host "[ERROR] Failed to download NASM automatically: $_" -ForegroundColor Red
        }
    }
}

# 2. Setup GCC (w64devkit - minimal portable GCC for Windows)
$gccFound = $false
$gccExe = Get-Command gcc -ErrorAction SilentlyContinue
if ($gccExe) {
    Write-Host "[+] GCC already installed on system: $($gccExe.Source)" -ForegroundColor Green
    $gccFound = $true
} else {
    $localGcc = Get-ChildItem -Path $toolsDir -Filter "gcc.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($localGcc) {
        Write-Host "[+] Local portable GCC found: $($localGcc.FullName)" -ForegroundColor Green
        $gccFound = $true
    }
}

if (-not $gccFound) {
    Write-Host "[*] Downloading lightweight portable GCC (w64devkit x86-64)..." -ForegroundColor Yellow
    $gccZip = Join-Path $toolsDir "w64devkit.zip"
    $gccUrl = "https://github.com/skeeto/w64devkit/releases/download/v2.0.0/w64devkit-1.20.0.zip"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $gccUrl -OutFile $gccZip -UseBasicParsing
        Write-Host "[+] Extracting GCC toolchain..." -ForegroundColor Yellow
        Expand-Archive -Path $gccZip -DestinationPath $toolsDir -Force
        Remove-Item $gccZip -Force -ErrorAction SilentlyContinue
        Write-Host "[+] Portable GCC ready!" -ForegroundColor Green
    } catch {
        Write-Host "[ERROR] Failed to download GCC automatically: $_" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host " Setup complete! Your environment is ready to build WattWise.       " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

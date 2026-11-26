# WattWise (Windows x86-64 Version)

This directory contains the Windows x86-64 source code, automated portable build scripts, and standalone executables for **WattWise**.

---

## 1. Zero-Installation 1-Click Execution (For Class Labs & Any Device)

If you are running WattWise on a school/university computer laboratory PC or any other device where NASM and GCC are **not installed or not configured in PATH**:

- **To run the High-Performance Edition (with CPU Hacks):**
  Double-click `run_hacks.bat` or `wattwise_with_hacks.exe`.
- **To run the Baseline Edition:**
  Double-click `run_baseline.bat` or `wattwise.exe`.

> **No installation or configuration needed!** The compiled `.exe` files run natively on any 64-bit Windows PC (Windows 10, Windows 11, etc.) without requiring administrative permissions, external runtimes, or compiler installations.

---

## 2. Files in This Directory

- `wattwise.asm`: Standard baseline NASM source code targeting the Microsoft x64 Calling Convention.
- `wattwise_with_hacks.asm`: High-Performance edition implementing hardware CPU hacks (reciprocal division, LEA scaling, branchless CMOV sort).
- `build.bat`: Smart build script that auto-detects system/lab compilers or downloads portable tools automatically.
- `build_hacks.bat`: Smart build script for the hardware-optimized edition.
- `build_all.bat`: 1-click script to assemble and link both editions.
- `setup_tools.bat` / `setup_tools.ps1`: Automated portable NASM and GCC downloader (zero-admin rights required).
- `run_baseline.bat`: 1-click launcher for `wattwise.exe`.
- `run_hacks.bat`: 1-click launcher for `wattwise_with_hacks.exe`.
- `wattwise.exe`: Standalone 64-bit baseline executable.
- `wattwise_with_hacks.exe`: Standalone 64-bit CPU-optimized executable.

---

## 3. How to Build From Source in Laboratory

The build scripts (`build.bat`, `build_hacks.bat`, `build_all.bat`) feature **smart automatic detection**:
1. Checks the Windows system `PATH`.
2. Automatically scans common laboratory directories (`C:\Program Files\NASM`, `C:\MinGW\bin`, `C:\msys64\mingw64\bin`, `C:\CodeBlocks\MinGW\bin`, `C:\TDM-GCC-64\bin`).
3. If not found on the computer, it automatically downloads lightweight portable standalone versions of NASM and GCC into a local `tools/` folder without needing Administrator access.

### 1-Click Build:
- **Build Baseline:** Double-click `build.bat`.
- **Build CPU-Optimized:** Double-click `build_hacks.bat`.
- **Build Both:** Double-click `build_all.bat`.

### Option B: Manual Command Line

- **Baseline:**
  ```cmd
  nasm -f win64 wattwise.asm -o wattwise.obj
  gcc -m64 wattwise.obj -o wattwise.exe
  ```

- **High-Performance Edition:**
  ```cmd
  nasm -f win64 wattwise_with_hacks.asm -o wattwise_with_hacks.obj
  gcc -m64 wattwise_with_hacks.obj -o wattwise_with_hacks.exe
  ```

---

## 4. How to Run

```cmd
:: Run baseline:
.\wattwise.exe

:: Run optimized edition:
.\wattwise_with_hacks.exe
```

Follow the on-screen menu to register appliances, calculate power consumption, estimate bills, rank energy consumers, and view energy recommendations.

---

## 5. Architectural CPU Hacks Highlight

See **`../documentation/CODE_EXPLANATION_HACKS.md`** for detailed cycle counts and mathematical proofs for the hardware hacks implemented in `wattwise_with_hacks.asm`:
- **Reciprocal Division:** Replaces 40-cycle `div` with invariant multipliers (`0xCCCCCCCCCCCCCCCD` and `0x28F5C28F5C28F5C3`), cutting latency to 4 cycles.
- **LEA Multiplication:** Single-cycle ALU operations for $\times 10$, $\times 100$, $\times 30$, and 72-byte record indexing.
- **Branchless Sort:** `cmovg` eliminates pipeline flushes from branch mispredictions.

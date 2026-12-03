# WattWise — Curated Errors Guide, Fixes & Assembly Syntax Reference

> **Branch:** `curated-error` (`main` is untouched)  
> **Zero-Install Lab Ready:** Both [`windows/wattwise_with_hacks.exe`](../windows/wattwise_with_hacks.exe) and [`windows/wattwise.exe`](../windows/wattwise.exe) are precompiled from the updated `.asm` sources, so [`Run_WattWise.bat`](../Run_WattWise.bat) runs immediately on any 64-bit Windows lab PC with **no installation required**.

---

## 1. Requirements & Lab Behavior Overview

All 9 project requirements and the bonus CPU hacks remain intact and runnable without crashes or infinite loops:
- **Menu `[1]` Register Appliance**, **`[2]` View All Appliances**, **`[3]` Update Appliance**, **`[4]` Delete Appliance**, and **`[9]` Exit Program** work normally.
- **CPU Hacks** in [`windows/wattwise_with_hacks.asm`](../windows/wattwise_with_hacks.asm) (`fast_divmod10`, `fast_divmod100`, `LEA` scaling/72-byte indexing, `cmov` branchless sort, `rep movsb`) remain in place.
- **Four classic, realistic x86-64 Assembly logic/ABI bugs** ("needs a few touch-ups") are present in Features `[5]`, `[6]`, `[7]`, and `[8]` so an instructor can spot them during a live lab test, explain why they happen, and walk through fixing them.

| # | Feature | Lab Symptom | Root Cause (Assembly Concept) |
|---|---|---|---|
| **1** | `[5]` Consumption | `ID` column shows daily kWh decimal digits (e.g., `60`, `80`) instead of `1`, `2`, `3` | **Register clobbering (`RDX`)** by `fast_divmod100` / `div` before `call printf` |
| **2** | `[6]` Bill Estimation | Monthly usage & bill are **half** of Option `[5]` (15 days instead of 30 days) | **Incomplete `LEA` scaling** (missing `add rax, rax` for `× 2` in `((x × 3) × 5) × 2`) / `imul rax, 15` |
| **3** | `[7]` Energy Ranking | Sorted **lowest-to-highest**; `#1 HIGHEST CONSUMER` shows the lowest device | **Inverted condition code** (`cmovl` instead of `cmovg`; `jge` instead of `jle`) |
| **4** | `[8]` Recommendations | Devices `> 100 kWh/mo` print **both** `HIGH` and `MODERATE` consumer blocks | **Branch fall-through** (missing `jmp .next_app` after printing `rec_high_cons`) |

---

## 2. Detailed Breakdown of Each Curated Error & Fix

### Error 1: `RDX` Register Clobbered Before `printf` (Feature `[5]` — Consumption)

- **Observed Symptom in Lab:**
  Running `[5] Calculate Electricity Consumption` with Electric Fan (75W, 8h -> `0.60 kWh`), Inverter Aircon (1200W, 8h -> `9.60 kWh`), and Smart Rice Cooker (600W, 3h -> `1.80 kWh`) outputs:
  ```text
  | ID   | Appliance Name         | Daily Usage     | Monthly Usage     |
  +------+------------------------+-----------------+-------------------+
  | 60   | Electric Fan           |        0.60 kWh |         18.00 kWh |
  | 60   | Inverter Aircon        |        9.60 kWh |        288.00 kWh |
  | 80   | Smart Rice Cooker      |        1.80 kWh |         54.00 kWh |
  ```
  The `ID` column prints `60`, `60`, `80` (the fractional part `.60` / `.80` of daily kWh) instead of `1`, `2`, `3`.

- **Where It Is:**
  - [`windows/wattwise_with_hacks.asm` (lines 1192–1201)](../windows/wattwise_with_hacks.asm#L1192-L1201) (`calculate_consumption`)
  - [`windows/wattwise.asm` (lines 1118–1129)](../windows/wattwise.asm#L1118-L1129) (`calculate_consumption`)

- **Current (Buggy) Syntax (`wattwise_with_hacks.asm`):**
  ```nasm
      lea rcx, [tbl_cons_row]     ; format string
      mov rdx, [rsi + OFFSET_ID]  ; ID ng appliance  <-- set too early!
      lea r8, [rsi + OFFSET_NAME] ; pangalan

  ; SPLIT DAILY WHOLE AT DECIMAL
      mov rax, r12
      call fast_divmod100         ; <-- OVERWRITES RAX (quotient) and RDX (remainder)!
      mov r9, rax                 ; 4th arg daily whole
      mov [rsp + 32], rdx         ; 5th arg daily decimal
      call printf
  ```
  *(In `wattwise.asm`, `xor edx, edx` and `div r10` likewise overwrite `RDX` after `mov rdx, [rsi + OFFSET_ID]`.)*

- **Fixed Syntax (`wattwise_with_hacks.asm`):**
  Move the `RCX`/`RDX`/`R8` argument setup **after** `fast_divmod100` (or `div r10` in `wattwise.asm`):
  ```nasm
  ; SPLIT DAILY WHOLE AT DECIMAL
      mov rax, r12
      call fast_divmod100
      mov r9, rax                 ; 4th arg daily whole
      mov [rsp + 32], rdx         ; 5th arg daily decimal

      lea rcx, [tbl_cons_row]     ; format string
      mov rdx, [rsi + OFFSET_ID]  ; ID ng appliance (safe from division)
      lea r8, [rsi + OFFSET_NAME] ; pangalan
      call printf
  ```

- **Why It Happens (Windows x64 ABI + Division Semantics):**
  - Under the **Windows x64 Microsoft ABI**, the first four integer/pointer arguments to a C function (`printf`) are passed in **`RCX`, `RDX`, `R8`, `R9`**, and the 5th+ arguments are placed on the stack starting at **`[rsp + 32]`** (just above the 32-byte shadow space).
  - Both x86 `div` (`RDX:RAX / src` -> `RAX = quotient`, `RDX = remainder`) and `fast_divmod100` return the **remainder in `RDX`**. Because `RDX` was loaded with the appliance ID *before* `fast_divmod100`/`div`, the division overwrote `RDX` with the remainder (`60`, `60`, `80`).

---

### Error 2: Incomplete `× 30` Scaling (`× 15` Instead of `× 30`) (Feature `[6]` — Bill Estimation)

- **Observed Symptom in Lab:**
  Even though Option `[5]` showed `18.00 kWh`, `288.00 kWh`, and `54.00 kWh` monthly, Option `[6] Calculate Electricity Bill` (which prints `30-day projection`) displays **half** the monthly usage and half the cost:
  ```text
  | 1    | Electric Fan           |          9.00 kWh | PHP         108.00 |
  | 2    | Inverter Aircon        |        144.00 kWh | PHP        1728.00 |
  | 3    | Smart Rice Cooker      |         27.00 kWh | PHP         324.00 |
  ```

- **Where It Is:**
  - [`windows/wattwise_with_hacks.asm` (lines 1304–1310)](../windows/wattwise_with_hacks.asm#L1304-L1310) (`calculate_bill`)
  - [`windows/wattwise.asm` (lines 1235–1242)](../windows/wattwise.asm#L1235-L1242) (`calculate_bill`)

- **Current (Buggy) Syntax:**
  - In `wattwise_with_hacks.asm`:
    ```nasm
    ; monthly kwh = daily * 30 (3*5*2)
        mov rax, [rsi + OFFSET_WATT]
        imul rax, [rsi + OFFSET_HOURS]
        call fast_divmod10
        lea rax, [rax + rax * 2]    ; x3
        lea rax, [rax + rax * 4]    ; x15 (missing * 2!)
        mov r13, rax                ; monthly kwh sa r13
    ```
  - In `wattwise.asm`:
    ```nasm
        imul rax, 15                ; 15 days instead of 30 days
        mov r13, rax                ; monthly kwh sa r13
    ```

- **Fixed Syntax:**
  - In `wattwise_with_hacks.asm`, add `add rax, rax` (or `shl rax, 1`) to double `15 × daily` into `30 × daily`:
    ```nasm
        lea rax, [rax + rax * 2]    ; x3
        lea rax, [rax + rax * 4]    ; x15
        add rax, rax                ; x30 na
        mov r13, rax                ; monthly kwh sa r13
    ```
  - In `wattwise.asm`, change `15` back to `30`:
    ```nasm
        imul rax, 30
        mov r13, rax                ; monthly kwh sa r13
    ```

- **Why It Happens (`LEA` Algebraic Multiplication):**
  - `lea` (Load Effective Address) computes `[base + index * scale]` where `scale` can only be `1`, `2`, `4`, or `8`.
  - To multiply by `30` without `imul`, `30` is factored into hardware-friendly steps (`30 = 3 × 5 × 2`):
    1. `lea rax, [rax + rax * 2]` -> `rax + 2 * rax = 3 * rax`
    2. `lea rax, [rax + rax * 4]` -> `rax + 4 * rax = 5 * rax = 15 * daily`
    3. `add rax, rax` -> `rax + rax = 2 * rax = 30 * daily`
  - Omitting the 3rd instruction leaves the result at `15 × daily`.

---

### Error 3: Inverted Sort Comparison (`cmovl` / `jge`) (Feature `[7]` — Energy Ranking)

- **Observed Symptom in Lab:**
  Option `[7] Energy Consumption Ranking` states `"Appliances sorted from highest to lowest energy consumption."`, but outputs them **lowest-to-highest**, and declares the smallest consumer `#1`:
  ```text
  | #1   | 1    | Electric Fan           |         18.00 kWh |          5.00% |
  | #2   | 3    | Smart Rice Cooker      |         54.00 kWh |         15.00% |
  | #3   | 2    | Inverter Aircon        |        288.00 kWh |         80.00% |

  [*] HIGHEST CONSUMER: 'Electric Fan' (ID #1) uses 18.00 kWh/month (5.00% of household total)
  ```

- **Where It Is:**
  - [`windows/wattwise_with_hacks.asm` (lines 1435–1438)](../windows/wattwise_with_hacks.asm#L1435-L1438) (`energy_ranking`)
  - [`windows/wattwise.asm` (lines 1374–1377)](../windows/wattwise.asm#L1374-L1377) (`energy_ranking`)

- **Current (Buggy) Syntax:**
  - In `wattwise_with_hacks.asm`:
    ```nasm
        mov rax, [r11 + r13 * 8]
        cmp rax, [r11 + r12 * 8]
        cmovl r12, r13              ; selects LESS-than (min) instead of GREATER-than (max)!
    ```
  - In `wattwise.asm`:
    ```nasm
        mov rax, [r11 + r13 * 8]
        cmp rax, [r11 + r12 * 8]
        jge .next_inner             ; skips swap when rank_kwh[j] >= rank_kwh[max_idx]!
        mov r12, r13
    ```

- **Fixed Syntax:**
  - In `wattwise_with_hacks.asm`, use `cmovg` (Conditional Move if Greater):
    ```nasm
        mov rax, [r11 + r13 * 8]
        cmp rax, [r11 + r12 * 8]
        cmovg r12, r13
    ```
  - In `wattwise.asm`, use `jle` (Jump if Less or Equal):
    ```nasm
        mov rax, [r11 + r13 * 8]
        cmp rax, [r11 + r12 * 8]
        jle .next_inner
        mov r12, r13
    ```

- **Why It Happens (`CMP` Flags & Signed Condition Suffixes):**
  - `cmp A, B` computes `A - B` (discarding the result) and updates CPU `RFLAGS` (`ZF`, `SF`, `OF`).
  - `cmovg` ("move if greater") triggers when `A > B` (`ZF=0` and `SF=OF`), finding the **maximum** for descending order. Using `cmovl` ("move if less", `SF != OF`) finds the **minimum**, flipping the sort to ascending.
  - Similarly in `wattwise.asm`, `jle .next_inner` skips updating `max_idx` when `rank_kwh[j] <= rank_kwh[max_idx]`. Flipping it to `jge .next_inner` skips when `rank_kwh[j] >= rank_kwh[max_idx]`, only updating on smaller elements.

---

### Error 4: Missing `jmp .next_app` Branch Fall-Through (Feature `[8]` — Recommendations)

- **Observed Symptom in Lab:**
  In `[8] Energy-Saving Recommendations`, any device consuming `> 100 kWh/month` (such as Inverter Aircon at `288.00 kWh/mo`) prints **both** the High Consumer warning **and** the Moderate Consumer notice:
  ```text
  --- Device #2: Inverter Aircon (1200 W, 8 hrs/day, 288.00 kWh/mo) ---
    ...
    [!] HIGH MONTHLY CONSUMER (>100 kWh/month):
        - Critical: This device contributes heavily to your monthly electric bill.
        - Recommendation: Target this device first for power reduction strategies.
    [i] MODERATE CONSUMER (50 - 100 kWh/month):
        - Status: Moderate energy usage profile.
        - Recommendation: Perform periodic cleaning/servicing to maintain optimal efficiency.
  ```

- **Where It Is:**
  - [`windows/wattwise_with_hacks.asm` (lines 1651–1661)](../windows/wattwise_with_hacks.asm#L1651-L1661) (`energy_recommendations`)
  - [`windows/wattwise.asm` (lines 1597–1607)](../windows/wattwise.asm#L1597-L1607) (`energy_recommendations`)

- **Current (Buggy) Syntax:**
  ```nasm
      cmp r14, 10000
      jbe .chk_mod
      lea rcx, [rec_high_cons]
      call printf
      ; <-- missing `jmp .next_app` here!

  .chk_mod:
      cmp r14, 5000
      jb .chk_low
      lea rcx, [rec_mod_cons]
      call printf
      jmp .next_app
  ```

- **Fixed Syntax:**
  Restore `jmp .next_app` right after `call printf` in the high-consumption branch:
  ```nasm
      cmp r14, 10000
      jbe .chk_mod
      lea rcx, [rec_high_cons]
      call printf
      jmp .next_app

  .chk_mod:
      cmp r14, 5000
      jb .chk_low
      lea rcx, [rec_mod_cons]
      call printf
      jmp .next_app
  ```

- **Why It Happens (Sequential Execution & `if / else if` Flow):**
  - Assembly has no curly braces `{}` or `else if` blocks—labels like `.chk_mod:` are just memory addresses.
  - Without an explicit unconditional jump (`jmp .next_app`) at the end of the `> 10000` (`> 100.00 kWh`) block, the CPU's instruction pointer (`RIP`) executes straight into `.chk_mod`. Because `28800 >= 5000`, `jb .chk_low` is not taken, so it prints `rec_mod_cons` as well.

---

## 3. Assembly Instructions & Syntax Quick Reference

| Instruction / Syntax | Meaning & Behavior | Role in WattWise |
|---|---|---|
| `mov dst, src` | Copies data from `src` to `dst` (`mov rdx, [rsi + OFFSET_ID]` reads 64-bit QWORD from memory). | Passing integer values and saving intermediate results. |
| `lea dst, [expr]` | **Load Effective Address** — computes `[base + index*scale + disp]` without dereferencing memory. | 1) Loading string addresses (`lea rcx, [tbl_cons_row]`); 2) Fast math (`lea rax, [rax + rax*4]` = `5x`). |
| `[reg + disp]` | Memory operand: base register plus constant byte offset (e.g. `OFFSET_ID = 0`, `OFFSET_NAME = 8`). | Accessing struct fields inside each 72-byte appliance record. |
| `[rsp + 32]` | Stack slot 32 bytes above `RSP` (right past the 32-byte Microsoft x64 shadow space). | Passing the 5th+ arguments to `printf` (`[rsp+32]`, `[rsp+40]`, `[rsp+48]`). |
| `xor reg, reg` | Bitwise XOR of a register with itself; clears it to `0` (`xor edx, edx` also zero-extends into 64-bit `RDX`). | Zeroing the upper 64 bits (`RDX`) before unsigned `div`. |
| `div src` | Unsigned 128-bit by 64-bit division: `(RDX:RAX) / src` -> **`RAX` = quotient**, **`RDX` = remainder**. | Splitting fixed-point hundredths into whole and decimal digits (baseline edition). |
| `imul dst, imm` | Signed integer multiply (`imul rax, 30`). | Computing `Watts * Hours` and `× 30` monthly projection (baseline edition). |
| `add dst, src` | Adds `src` to `dst` (`add rax, rax` doubles `RAX` in 1 cycle). | Final `× 2` step of `((x × 3) × 5) × 2 = 30x`. |
| `cmp a, b` | Computes `a - b` without storing result; sets CPU flags (`ZF`, `SF`, `OF`, `CF`). | Comparing two consumption values or threshold limits (`10000`, `5000`). |
| `cmovg` / `cmovl` | Conditional Move (`g` = signed greater, `l` = signed less). Copies `src` to `dst` **only** if flags match, with no branch jump. | Branchless Selection Sort inner loop in `wattwise_with_hacks.asm`. |
| `jbe` / `jb` | Unsigned Jump if Below or Equal (`<=`) / Jump if Below (`<`). | Tier comparisons (`10000`, `5000`) in `energy_recommendations`. |
| `jle` / `jge` | Signed Jump if Less or Equal (`<=`) / Greater or Equal (`>=`). | Selection sort inner loop jump in `wattwise.asm`. |
| `jmp label` | Unconditional jump to `label` (`RIP = label`). | Exiting an `if` branch so it does not fall through into `else if`. |
| `call proc` | Pushes return address onto stack and jumps to `proc` (`fast_divmod100`, `printf`). | Calling internal helper routines or C runtime functions. |

---

## 4. Rebuilding After Fixing in the Lab

Once your professor helps you apply the fixes in [`windows/wattwise_with_hacks.asm`](../windows/wattwise_with_hacks.asm) and/or [`windows/wattwise.asm`](../windows/wattwise.asm):
- Run [`Build_All.bat`](../Build_All.bat) (or `windows\build_hacks.bat` / `windows\build.bat`), or compile manually:
  ```cmd
  nasm -f win64 windows\wattwise_with_hacks.asm -o windows\wattwise_with_hacks.obj
  gcc -m64 windows\wattwise_with_hacks.obj -o windows\wattwise_with_hacks.exe
  ```

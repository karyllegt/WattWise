# WattWise — Tagalog Lab Script at Paliwanag ng Mga Bug, Syntax, at Variables

> **Branch:** `curated-error` (hindi ginalaw ang `main`)  
> **Related Guide:** [`CURATED_ERRORS_GUIDE.md`](CURATED_ERRORS_GUIDE.md)

---

## 1. Short Spoken Script (Para sa Lab Check ni Prof)

> *"Sir, gumagana na po lahat ng 9 features ng WattWise, pero may 4 pa pong bugs sa Options 5 to 8 na kailangan naming ayusin:*
> 1. *Sa **Option 5 (Consumption)**, mali yung lumalabas sa `ID` column—yung decimal digits ng kWh yung nadi-display imbes na ID, kasi nao-overwrite yung `RDX` register ng division (`fast_divmod100` / `div`) bago mag-`printf`.*
> 2. *Sa **Option 6 (Electricity Bill)**, kalahati lang yung computation—15 days lang imbes na 30 days, kasi kulang ng final `* 2` (`add rax, rax`) sa `LEA` multiplication namin (o `15` imbes na `30` sa baseline).*
> 3. *Sa **Option 7 (Energy Ranking)**, baliktad yung sort—lowest to highest imbes na highest to lowest, kasi `cmovl` yung nagamit namin imbes na `cmovg` (`jge` imbes na `jle` sa baseline).*
> 4. *Sa **Option 8 (Recommendations)**, pag lagpas 100 kWh yung appliance, lumalabas pareho yung `HIGH` at `MODERATE` warning, kasi nakulangan ng `jmp .next_app` kaya nag-fall through siya sa sunod na block."*

---

## 2. Quick 1-Liners (Kapag Nag-Test si Prof Isa-Isa)

- **Option `[5]`:** *"Na-overwrite ng remainder sa `RDX` yung appliance ID kasi nauna yung `mov rdx` bago yung `fast_divmod100` / `div`."*
- **Option `[6]`:** *"Naging 15 days lang yung multiply imbes na 30—nakalimutan yung panghuling `add rax, rax` (`× 2`) sa `3 × 5 × 2`."*
- **Option `[7]`:** *"Nabaliktad yung condition code—`cmovl` (less) yung nalagay imbes na `cmovg` (greater) kaya ascending yung sort."*
- **Option `[8]`:** *"Nakalimutan yung `jmp .next_app` pagkatapos ng High Consumer, kaya tumuloy pa rin siya sa Moderate block."*

---

## 3. Paliwanag ng Mga Syntax, Registers, at Variables (Tagalog)

### A. Mga Registers & Calling Convention (Sanhi at Ayos ng Error #1)

| Syntax / Register | Purpose (Para Saan Ito sa Code) | Koneksyon sa Bug #1 (`Option [5]`) |
|---|---|---|
| `RCX`, `RDX`, `R8`, `R9` | Sa **Windows x64 ABI**, dito pinapasa ang unang 4 na arguments papuntang `printf` (`1st=RCX`, `2nd=RDX`, `3rd=R8`, `4th=R9`). | Dito nakasalalay ang ayos ng pagpasa ng arguments sa `tbl_cons_row`. |
| `[rsp + 32]` | Stack location paglampas ng 32-byte shadow space — dito nilalagay ang **5th argument** ng `printf` (`[rsp + 40]` para sa 6th, `[rsp + 48]` para sa 7th). | Dito nilalagay ang daily decimal (`rdx`) at monthly whole/decimal. |
| `RAX` at `RDX` (sa division) | Parehong ang `div` instruction at ang `fast_divmod100` helper ay nagbabalik ng **quotient sa `RAX`** at **remainder sa `RDX`**. | **Ito ang sanhi ng bug:** nilagay muna sa `RDX` ang `OFFSET_ID`, tapos tinawag ang `fast_divmod100` / `div`, kaya napalitan ng remainder (`.60` -> `60`) ang ID! **Ayos:** ilipat ang `mov rdx, [rsi + OFFSET_ID]` *pagkatapos* ng `fast_divmod100` / `div`. |
| `xor edx, edx` | Nililinis (ginagawang `0`) ang upper 64 bits ng `RDX:RAX` bago mag-unsigned `div` sa baseline [`windows/wattwise.asm`](../windows/wattwise.asm). | Kaya nabubura din ang naunang laman ng `RDX` kapag nauna ito sa `div`. |
| `RSI` & `OFFSET_ID`, `OFFSET_NAME` | Ang `RSI` ay may address ng kasalukuyang 72-byte record sa `appliance_table`. Ang `OFFSET_ID` (`0`) at `OFFSET_NAME` (`8`) ang byte offsets ng ID at pangalan sa loob ng record. | `[rsi + OFFSET_ID]` = kinukuha ang numeric ID; `[rsi + OFFSET_NAME]` = kinukuha ang string address ng pangalan. |
| `tbl_cons_row` | Format string sa `.data` section para sa bawat row ng table sa Option `[5]`. | Ito ang 1st argument sa `RCX` para sa `printf`. |

---

### B. Arithmetic & `LEA` Scaling (Sanhi at Ayos ng Error #2)

| Syntax / Instruction | Purpose (Para Saan Ito sa Code) | Koneksyon sa Bug #2 (`Option [6]`) |
|---|---|---|
| `fast_divmod10` | CPU hack helper na nagdi-divide ng `RAX` sa `10` gamit ang magic multiplier (`0xCCCCCCCCCCCCCCCD`) imbes na mabagal na `div`. | Ginagamit para kunin ang daily kWh hundredths: `(Watts * Hours) / 10`. |
| `lea rax, [rax + rax * 2]` | **Load Effective Address** na ginagamit pang-multiply nang walang `imul`: `rax + (2 * rax) = 3 * rax`. | Unang step ng `× 30` scaling (`daily * 3`). |
| `lea rax, [rax + rax * 4]` | Pangalawang step: `rax + (4 * rax) = 5 * rax`. Kapag pinagsama sa nauna, nagiging `(daily * 3) * 5 = 15 * daily`. | **Kulang dito:** hanggang `× 15` lang ang na-compute kaya kalahati ang monthly kWh at bill! |
| `add rax, rax` | Dinadoble ang laman ng `RAX` (`rax + rax = 2 * rax`) sa 1 cycle lang. | **Ito ang kulang na fix** sa [`windows/wattwise_with_hacks.asm`](../windows/wattwise_with_hacks.asm) para maging `(15 * daily) * 2 = 30 * daily`. |
| `imul rax, 15` -> `imul rax, 30` | Signed integer multiply sa baseline [`windows/wattwise.asm`](../windows/wattwise.asm). | Napalitan ng `15` imbes na `30`; ibalik lang sa `30` para maayos ang 30-day bill. |
| `r12` at `r13` (sa `calculate_bill`) | `r12` = rate per kWh (naka-`×100`, hal. `12.00` -> `1200`); `r13` = computed monthly kWh (naka-`×100`). | Kapag kulang ang `r13` (15 days lang), kalahati rin ang `(r13 * r12) / 100` na monthly cost. |

---

### C. Sorting Flags & Conditional Moves/Jumps (Sanhi at Ayos ng Error #3)

| Syntax / Variable | Purpose (Para Saan Ito sa Code) | Koneksyon sa Bug #3 (`Option [7]`) |
|---|---|---|
| `rank_kwh` at `rank_indices` | Mga QWORD (8-byte) array sa `.bss`: hawak ng `rank_kwh` ang monthly kWh ng bawat device, at hawak ng `rank_indices` ang original index nito sa `appliance_table`. | `[r11 + r13 * 8]` = `rank_kwh[j]`; `[r11 + r12 * 8]` = `rank_kwh[max_idx]`. |
| `r12` (`max_idx`) at `r13` (`j`) | Sa Selection Sort inner loop, `r12` ang index ng pinakamalaking value so far, at `r13` ang kasalukuyang tinitingnang element. | Pagkatapos ng inner loop, pinagpapalit ang index `i` (`rbx`) at `max_idx` (`r12`). |
| `cmp rax, [r11 + r12 * 8]` | Kinukumpara ang `rank_kwh[j]` laban sa `rank_kwh[max_idx]` (`A - B`) at ina-update ang CPU `RFLAGS` (`ZF`, `SF`, `OF`). | Dito nakabase ang desisyon kung papalitan ang `max_idx`. |
| `cmovl r12, r13` vs `cmovg r12, r13` | Conditional Move (branchless, walang jump): `cmovl` = move if **Less** (`<`); `cmovg` = move if **Greater** (`>`). | **`cmovl` ang sanhi** sa `wattwise_with_hacks.asm` — pinili nito ang *pinakamababa* imbes na pinakamataas! **Ayos:** palitan ng `cmovg r12, r13`. |
| `jge .next_inner` vs `jle .next_inner` | Conditional Jump sa [`windows/wattwise.asm`](../windows/wattwise.asm): `jge` = jump if **Greater or Equal** (`>=`); `jle` = jump if **Less or Equal** (`<=`). | **`jge` ang sanhi** sa baseline — ini-skip nito kapag mas malaki yung bago! **Ayos:** palitan ng `jle .next_inner`. |
| `appliance_count` | Global QWORD variable na may bilang ng registered appliances. | Ginagamit bilang loop limit ng sorting at pag-print ng ranked table. |

---

### D. Control Flow & Unconditional Jump (Sanhi at Ayos ng Error #4)

| Syntax / Label | Purpose (Para Saan Ito sa Code) | Koneksyon sa Bug #4 (`Option [8]`) |
|---|---|---|
| `r14` (sa `energy_recommendations`) | Nagtatago ng monthly kWh hundredths ng kasalukuyang appliance (`100.00 kWh` = `10000`, `50.00 kWh` = `5000`). | Kinukumpara sa `10000` at `5000` para malaman kung High, Moderate, o Low consumer. |
| `jbe .chk_mod` / `jb .chk_low` | Unsigned comparisons: `jbe` = Jump if Below or Equal (`<=`); `jb` = Jump if Below (`<`). | Kung `r14 <= 10000`, tatalon sa `.chk_mod`; kung `r14 < 5000`, tatalon sa `.chk_low`. |
| `rec_high_cons`, `rec_mod_cons`, `rec_low_cons` | Mga text warning blocks sa `.data` para sa High (`>100`), Moderate (`50–100`), at Low (`<50`) tiers. | Dapat isa lang sa tatlong tier na ito ang ma-print per appliance. |
| `jmp .next_app` | **Unconditional jump** — tumatalon diretso sa susunod na appliance (`.next_app`) at nilalaktawan ang mga natitirang `else if` labels. | **Kulang ito pagkatapos ng `call printf` sa `rec_high_cons`:** sa Assembly walang `{ }`, kaya kapag walang `jmp .next_app`, dere-deretso ang CPU pababa sa `.chk_mod` at nagpi-print din ng `rec_mod_cons`! |

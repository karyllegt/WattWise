; ==============================================================================
; WattWise - Household Electricity Consumption Tracker (Optimized Edition)
; Arch: Windows x86-64 (Microsoft ABI)
; Assembler: NASM (win64)
; Linker: GCC (MinGW-w64) -> msvcrt / ucrt
;
; ==============================================================================
; NOTES ON CPU OPTIMIZATIONS / HARDWARE HACKS (para sa bonus points sa lab):
; 1. LEA imbes na IMUL:
;    - x * 10 = ((x * 5) * 2) gamit `lea rax, [rax + rax*4]` + `add rax, rax`
;      (2 single-cycle ALU ops lang vs 3-4 cycles ng imul)
;    - x * 100 = ((x * 25) * 4) gamit 2 LEAs + shl 2.
; 2. Record Offset nang walang IMUL:
;    - 72 bytes per record. Imbes na `imul rax, 72`, gawin nating:
;      offset = (index * 9) * 8 gamit `lea rax, [index + index*8]` + `shl rax, 3`.
;      2 cycles lang vs 4 cycles ng imul.
; 3. Reciprocal Div/Mod (Granlund-Montgomery method):
;    - Iwas sa mabagal na ~40-cycle hardware DIV; magic constants + bit-shift na lang:
;      * fast_divmod10:  0xCCCCCCCCCCCCCCCD (~4 cycles na lang)
;      * fast_divmod100: 0x28F5C28F5C28F5C3 (~4 cycles na lang)
; 4. Branchless Selection gamit CMOV:
;    - Sa inner loop ng selection sort, `cmovg` na lang imbes na jump
;      para iwas branch misprediction / pipeline flush.
; 5. REP MOVSB sa record shift:
;    - Pag nag-delete, `rep movsb` + `cld` para mabilis yung memory copy.
; 6. Zero-latency clear:
;    - `xor reg, reg` imbes na `mov reg, 0` (0 latency sa register renaming).
; ==============================================================================

default rel
bits 64

; ------------------------------------------------------------------------------
; C runtime functions na gagamitin
; ------------------------------------------------------------------------------
extern printf
extern getchar
extern puts
extern fflush
extern exit

; ------------------------------------------------------------------------------
; Constants
; ------------------------------------------------------------------------------
RECORD_SIZE     equ 72          ; 72 bytes per appliance record
MAX_RECORDS     equ 20          ; max 20 appliances lang muna
NAME_LEN        equ 32          ; max chars ng name (kasama na null)

; Offsets sa bawat record
OFFSET_ID       equ 0           ; uint64 (8 bytes)
OFFSET_NAME     equ 8           ; char[32] (32 bytes)
OFFSET_WATT     equ 40          ; uint64 (8 bytes)
OFFSET_HOURS    equ 48          ; uint64 (8 bytes)
OFFSET_PAD      equ 56          ; 16 bytes padding / reserved

section .data
    ; State vars
    appliance_count dq 0
    next_id         dq 1

    ; Common strings & UI headers
    banner_line     db "==================================================================", 10, 0
    banner_sub      db "------------------------------------------------------------------", 10, 0
    title_banner    db 10, \
                       "==================================================================", 10, \
                       "    WattWise - Household Electricity Tracker [CPU-Optimized]      ", 10, \
                       "          Assembly Language (x86-64 with Hardware Hacks)          ", 10, \
                       "==================================================================", 10, 0

    menu_text       db "  [1] Register Appliance", 10, \
                       "  [2] View All Appliances", 10, \
                       "  [3] Update Appliance", 10, \
                       "  [4] Delete Appliance", 10, \
                       "  [5] Calculate Electricity Consumption", 10, \
                       "  [6] Calculate Electricity Bill", 10, \
                       "  [7] Energy Consumption Ranking", 10, \
                       "  [8] Energy Saving Recommendations", 10, \
                       "  [9] Exit Program", 10, \
                       "------------------------------------------------------------------", 10, \
                       "Select an option (1-9): ", 0

    str_invalid_opt db 10, "[!] Invalid choice! Please enter a number from 1 to 9.", 10, 0
    str_press_enter db 10, "Press [Enter] to return to the main menu...", 0
    str_empty_db    db 10, "[i] No appliances registered yet. Please register an appliance first.", 10, 0
    str_full_db     db 10, "[!] Error: Database capacity reached (maximum 20 appliances).", 10, 0
    str_goodbye     db 10, "Thank you for using WattWise (Optimized Edition)! Goodbye.", 10, 0

    ; Register strings
    hdr_register    db 10, ">>> [1] REGISTER NEW APPLIANCE <<<", 10, 0
    prompt_name     db "Enter appliance name: ", 0
    prompt_watt     db "Enter rated wattage (Watts, 1 - 100000): ", 0
    prompt_hours    db "Enter daily operating hours (1 - 24): ", 0
    err_empty_name  db "[!] Error: Appliance name cannot be blank.", 10, 0
    err_invalid_num db "[!] Error: Invalid numeric input. Please enter a valid positive number.", 10, 0
    err_watt_range  db "[!] Error: Wattage must be between 1 and 100,000 W.", 10, 0
    err_hour_range  db "[!] Error: Daily operating hours must be between 1 and 24 hours.", 10, 0
    msg_reg_success db 10, "[+] Appliance '%s' successfully registered with ID #%lld!", 10, 0

    ; View strings
    hdr_view        db 10, ">>> [2] REGISTERED APPLIANCES <<<", 10, 0
    tbl_view_hdr    db "+------+------------------------+--------------+-----------------+", 10, \
                       "| ID   | Appliance Name         | Wattage (W)  | Daily Hours (h) |", 10, \
                       "+------+------------------------+--------------+-----------------+", 10, 0
    tbl_view_row    db "| %-4lld | %-22.22s | %12lld | %15lld |", 10, 0
    tbl_view_ftr    db "+------+------------------------+--------------+-----------------+", 10, \
                       "Total Appliances: %lld", 10, 0

    ; Update strings
    hdr_update      db 10, ">>> [3] UPDATE APPLIANCE <<<", 10, 0
    prompt_upd_id   db "Enter Appliance ID to update: ", 0
    err_id_notfound db "[!] Error: Appliance with ID #%lld does not exist.", 10, 0
    info_curr_vals  db 10, "Current details for Appliance #%lld:", 10, \
                           "  Name:  %s", 10, \
                           "  Power: %lld W", 10, \
                           "  Hours: %lld hrs/day", 10, 10, \
                           "Enter updated values:", 10, 0
    msg_upd_success db 10, "[+] Appliance #%lld successfully updated!", 10, 0

    ; Delete strings
    hdr_delete      db 10, ">>> [4] DELETE APPLIANCE <<<", 10, 0
    prompt_del_id   db "Enter Appliance ID to delete: ", 0
    msg_del_success db 10, "[+] Appliance #%lld ('%s') successfully deleted.", 10, 0

    ; Consumption strings
    hdr_consumption db 10, ">>> [5] ELECTRICITY CONSUMPTION ANALYSIS <<<", 10, \
                           "Formula: Daily kWh = (Watts * Hours) / 1000", 10, \
                           "         Monthly kWh = Daily kWh * 30 days", 10, 0
    tbl_cons_hdr    db "+------+------------------------+-----------------+-------------------+", 10, \
                       "| ID   | Appliance Name         | Daily Usage     | Monthly Usage     |", 10, \
                       "+------+------------------------+-----------------+-------------------+", 10, 0
    tbl_cons_row    db "| %-4lld | %-22.22s | %8lld.%02lld kWh | %10lld.%02lld kWh |", 10, 0
    tbl_cons_ftr    db "+------+------------------------+-----------------+-------------------+", 10, \
                       "| TOTAL HOUSEHOLD CONSUMPTION   | %8lld.%02lld kWh | %10lld.%02lld kWh |", 10, \
                       "+-------------------------------+-----------------+-------------------+", 10, 0

    ; Bill estimation strings
    hdr_bill        db 10, ">>> [6] ELECTRICITY BILL ESTIMATION <<<", 10, \
                           "Calculates estimated monthly cost based on electricity rate.", 10, 0
    prompt_rate     db "Enter electricity tariff rate per kWh (PHP, e.g. 12.00): ", 0
    err_rate_range  db "[!] Error: Rate must be greater than 0 (e.g. 12.00 or 10.50).", 10, 0
    tbl_bill_hdr    db 10, "Rate Applied: PHP %lld.%02lld per kWh (30-day projection)", 10, \
                       "+------+------------------------+-------------------+--------------------+", 10, \
                       "| ID   | Appliance Name         | Monthly Usage     | Monthly Cost (PHP) |", 10, \
                       "+------+------------------------+-------------------+--------------------+", 10, 0
    tbl_bill_row    db "| %-4lld | %-22.22s | %10lld.%02lld kWh | PHP %11lld.%02lld |", 10, 0
    tbl_bill_ftr    db "+------+------------------------+-------------------+--------------------+", 10, \
                       "| TOTAL ESTIMATED MONTHLY BILL                       | PHP %11lld.%02lld |", 10, \
                       "+---------------------------------------------------+--------------------+", 10, 0

    ; Ranking strings
    hdr_ranking     db 10, ">>> [7] ENERGY CONSUMPTION RANKING <<<", 10, \
                           "Appliances sorted from highest to lowest energy consumption.", 10, 0
    tbl_rank_hdr    db "+------+------+------------------------+-------------------+----------------+", 10, \
                       "| Rank | ID   | Appliance Name         | Monthly Usage     | Share of Total |", 10, \
                       "+------+------+------------------------+-------------------+----------------+", 10, 0
    tbl_rank_row    db "| #%-3lld | %-4lld | %-22.22s | %10lld.%02lld kWh | %10lld.%02lld%% |", 10, 0
    tbl_rank_ftr    db "+------+------+------------------------+-------------------+----------------+", 10, 0
    msg_top_consumer_str db 10, "[*] HIGHEST CONSUMER: '%s' (ID #%lld) uses %lld.%02lld kWh/month (%lld.%02lld%% of household total)", 10, 0

    ; Recommendations strings
    hdr_recommend   db 10, ">>> [8] ENERGY-SAVING RECOMMENDATIONS <<<", 10, \
                           "Personalized energy efficiency assessment for registered devices.", 10, 0
    rec_app_hdr     db 10, "--- Device #%lld: %s (%lld W, %lld hrs/day, %lld.%02lld kWh/mo) ---", 10, 0
    rec_high_watt   db "  [!] HIGH POWER RATING (>1000 W):", 10, \
                       "      - Drawbacks: High peak load increases demand charges.", 10, \
                       "      - Recommendation: Avoid running simultaneously with other heavy loads.", 10, \
                       "      - Check if high-efficiency inverter alternative is available.", 10, 0
    rec_long_hours  db "  [!] PROLONGED OPERATION (>12 hrs/day):", 10, \
                       "      - Drawbacks: Continuous usage significantly inflates monthly billing.", 10, \
                       "      - Recommendation: Use a programmable timer or thermostat to cut idle time.", 10, 0
    rec_high_cons   db "  [!] HIGH MONTHLY CONSUMER (>100 kWh/month):", 10, \
                       "      - Critical: This device contributes heavily to your monthly electric bill.", 10, \
                       "      - Recommendation: Target this device first for power reduction strategies.", 10, 0
    rec_mod_cons    db "  [i] MODERATE CONSUMER (50 - 100 kWh/month):", 10, \
                       "      - Status: Moderate energy usage profile.", 10, \
                       "      - Recommendation: Perform periodic cleaning/servicing to maintain optimal efficiency.", 10, 0
    rec_low_cons    db "  [+] EFFICIENT CONSUMER (<50 kWh/month):", 10, \
                       "      - Status: Low energy consumption. Well within efficient parameters.", 10, 0

    general_tips    db 10, "===================== GENERAL ENERGY SAVING TIPS =====================", 10, \
                           " 1. Unplug appliances on standby mode to eliminate phantom loads.", 10, \
                           " 2. Keep refrigerator coils clean and set temperature to recommended 3-4 deg C.", 10, \
                           " 3. Use LED lighting which consumes up to 80%% less power than incandescent bulbs.", 10, \
                           " 4. Run washing machines and heavy devices with full loads to maximize efficiency.", 10, \
                           "======================================================================", 10, 0

section .bss
    ; Array storage: 20 records x 72 bytes = 1440 bytes
    appliance_table resb (MAX_RECORDS * RECORD_SIZE)

    ; Input buffers
    line_buf        resb 128
    temp_name       resb NAME_LEN

    ; Temp arrays pang-ranking
    rank_indices    resq MAX_RECORDS    ; record index (0..count-1)
    rank_kwh        resq MAX_RECORDS    ; monthly kWh na naka-hundredths (iwas float)

; ==============================================================================
; CODE SECTION
; ==============================================================================
section .text
global main

; ==============================================================================
; HACK: FAST DIV/MOD BY 10 (walang slow DIV instruction)
; ==============================================================================
; Granlund-Montgomery magic multiplier imbes na 40-cycle hardware div.
; Input:  RAX = N (uint64)
; Output: RAX = quotient (N / 10), RDX = remainder (N % 10)
; Safe lahat ng regs except RAX & RDX.
fast_divmod10:
    push rbx
    push rcx
    mov rbx, rax                ; keep original N sa rbx
    mov rcx, 0xCCCCCCCCCCCCCCCD
    mul rcx                     ; RDX = (N * 0xCCCCCCCCCCCCCCCD) >> 64
    shr rdx, 3                  ; RDX = q
    ; rem = N - q*10 = N - ((q*5)*2) gamit LEA + ADD
    lea rax, [rdx + rdx * 4]
    add rax, rax
    sub rbx, rax                ; rbx = rem
    mov rax, rdx                ; RAX = q
    mov rdx, rbx                ; RDX = rem
    pop rcx
    pop rbx
    ret

; ==============================================================================
; HACK: FAST DIV/MOD BY 100 (walang slow DIV instruction)
; ==============================================================================
; Magic multiplier 0x28F5C28F5C28F5C3 imbes na 40-cycle hardware div.
; Input:  RAX = N (uint64)
; Output: RAX = quotient (N / 100), RDX = remainder (N % 100)
; Safe lahat ng regs except RAX & RDX.
fast_divmod100:
    push rbx
    push rcx
    mov rbx, rax                ; keep original N sa rbx
    shr rax, 2                  ; RAX = N >> 2
    mov rcx, 0x28F5C28F5C28F5C3
    mul rcx                     ; RDX = ((N >> 2) * magic) >> 64
    shr rdx, 2                  ; RDX = q
    ; rem = N - q*100 = N - (((q*5)*5)*4) gamit 2 LEAs + SHL
    lea rax, [rdx + rdx * 4]    ; q * 5
    lea rax, [rax + rax * 4]    ; q * 25
    shl rax, 2                  ; q * 100
    sub rbx, rax                ; rbx = rem
    mov rax, rdx                ; RAX = q
    mov rdx, rbx                ; RDX = rem
    pop rcx
    pop rbx
    ret

; ------------------------------------------------------------------------------
; flush_stdout: flush buffer para lumabas agad yung print bago mag-input
; ------------------------------------------------------------------------------
flush_stdout:
    sub rsp, 40
    xor ecx, ecx
    call fflush
    add rsp, 40
    ret

; ------------------------------------------------------------------------------
; main: entry point
; ------------------------------------------------------------------------------
main:
    push rbp
    mov rbp, rsp
    sub rsp, 48                 ; 32 shadow space + 16 align/locals

.main_loop:
    call display_menu
    call read_line              ; basa ng input papuntang line_buf
    cmp rax, -1
    je .opt9                    ; pag EOF, exit na lang nang maayos

    ; check unang char ng piniling option
    lea rsi, [line_buf]
    movzx eax, byte [rsi]
    test al, al
    jz .invalid_option

    ; check kung lagpas 1 char yung tinype bago mag-Enter
    cmp byte [rsi + 1], 0
    jne .invalid_option

    cmp al, '1'
    je .opt1
    cmp al, '2'
    je .opt2
    cmp al, '3'
    je .opt3
    cmp al, '4'
    je .opt4
    cmp al, '5'
    je .opt5
    cmp al, '6'
    je .opt6
    cmp al, '7'
    je .opt7
    cmp al, '8'
    je .opt8
    cmp al, '9'
    je .opt9

.invalid_option:
    lea rcx, [str_invalid_opt]
    call printf
    call flush_stdout
    call wait_for_enter
    jmp .main_loop

.opt1:
    call register_appliance
    call wait_for_enter
    jmp .main_loop

.opt2:
    call view_appliances
    call wait_for_enter
    jmp .main_loop

.opt3:
    call update_appliance
    call wait_for_enter
    jmp .main_loop

.opt4:
    call delete_appliance
    call wait_for_enter
    jmp .main_loop

.opt5:
    call calculate_consumption
    call wait_for_enter
    jmp .main_loop

.opt6:
    call calculate_bill
    call wait_for_enter
    jmp .main_loop

.opt7:
    call energy_ranking
    call wait_for_enter
    jmp .main_loop

.opt8:
    call energy_recommendations
    call wait_for_enter
    jmp .main_loop

.opt9:
    lea rcx, [str_goodbye]
    call printf
    call flush_stdout
    xor eax, eax
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; display_menu: print lang yung title banner + menu
; ------------------------------------------------------------------------------
display_menu:
    sub rsp, 40
    lea rcx, [title_banner]
    call printf
    lea rcx, [menu_text]
    call printf
    call flush_stdout
    add rsp, 40
    ret

; ------------------------------------------------------------------------------
; wait_for_enter: pause muna bago bumalik sa menu
; ------------------------------------------------------------------------------
wait_for_enter:
    sub rsp, 40
    lea rcx, [str_press_enter]
    call printf
    call flush_stdout
    call read_line
    add rsp, 40
    ret

; ------------------------------------------------------------------------------
; read_line: basa ng 1 line from stdin via getchar -> line_buf
; handle na rin \r\n, \n, tapos trim trailing whitespace.
; returns RAX = trimmed len, or -1 pag EOF agad
; ------------------------------------------------------------------------------
read_line:
    push rbx
    push rdi
    push rsi
    sub rsp, 32

    lea rdi, [line_buf]
    xor ebx, ebx                ; char count

.rl_loop:
    call getchar
    cmp eax, -1                 ; EOF
    je .rl_eof
    cmp eax, 10                 ; '\n'
    je .rl_done
    cmp eax, 13                 ; '\r'
    je .rl_loop

    cmp ebx, 126                ; check buffer limit
    jge .rl_loop                ; tapon na sobra hanggang newline
    mov byte [rdi + rbx], al
    inc ebx
    jmp .rl_loop

.rl_eof:
    test ebx, ebx
    jnz .rl_done                ; pag may nabasa pa, tapusin muna string
    mov rax, -1                 ; signal EOF
    jmp .rl_ret

.rl_done:
    mov byte [rdi + rbx], 0     ; null terminate

    ; trim spaces sa dulo
.trim_trailing:
    test ebx, ebx
    jz .done_trim
    dec ebx
    movzx edx, byte [rdi + rbx]
    cmp dl, ' '
    je .cut_char
    cmp dl, 9                   ; tab
    je .cut_char
    inc ebx                     ; balik sa tamang count
    jmp .done_trim
.cut_char:
    mov byte [rdi + rbx], 0
    jmp .trim_trailing

.done_trim:
    mov rax, rbx                ; return length

.rl_ret:
    add rsp, 32
    pop rsi
    pop rdi
    pop rbx
    ret

; ------------------------------------------------------------------------------
; parse_uint: convert ASCII uint galing buffer sa RCX
; HACK: LEA+ADD gamit para x*10 (iwas imul)
; returns RAX = value, RDX = 0 pag ok, 1 pag invalid/empty
; ------------------------------------------------------------------------------
parse_uint:
    xor rax, rax                ; accumulator
    xor r8, r8                  ; digit count
    mov r9, rcx                 ; current ptr

    ; skip spaces sa unahan
.skip_sp:
    movzx edx, byte [r9]
    cmp dl, ' '
    je .inc_skip
    cmp dl, 9
    je .inc_skip
    jmp .check_start
.inc_skip:
    inc r9
    jmp .skip_sp

.check_start:
    movzx edx, byte [r9]
    test dl, dl
    jz .fail                    ; empty string

.loop:
    movzx edx, byte [r9]
    test dl, dl
    jz .success
    cmp dl, '0'
    jb .fail
    cmp dl, '9'
    ja .fail

    sub dl, '0'
    ; HACK: rax = rax * 10 via (rax * 5) * 2 (2 cycles lang vs imul)
    lea rax, [rax + rax * 4]
    add rax, rax
    movzx rdx, dl
    add rax, rdx
    inc r8
    inc r9
    jmp .loop

.success:
    test r8, r8
    jz .fail
    xor edx, edx                ; RDX = 0 (ok)
    ret

.fail:
    mov edx, 1                  ; RDX = 1 (error)
    ret

; ------------------------------------------------------------------------------
; parse_rate_fixed_point: parse rate string into hundredths (iwas float)
; e.g. "12" -> 1200, "12.5" -> 1250, "12.05" -> 1205, "11.75" -> 1175
; HACK: LEA + bit-shift para x10 at x100 (0 IMUL)
; returns RAX = hundredths, RDX = 0 pag ok, 1 pag invalid / <= 0
; ------------------------------------------------------------------------------
parse_rate_fixed_point:
    push rbx
    push rsi
    push rdi
    sub rsp, 32

    mov rsi, rcx
    xor eax, eax                ; whole part
    xor ebx, ebx                ; decimal part (hundredths)
    xor r8d, r8d                ; flag kung may '.' na
    xor r9d, r9d                ; frac digits count
    xor r10d, r10d              ; whole digits count

    ; skip spaces sa unahan
.p_skip:
    movzx edx, byte [rsi]
    cmp dl, ' '
    je .p_inc
    cmp dl, 9
    je .p_inc
    jmp .p_parse_loop
.p_inc:
    inc rsi
    jmp .p_skip

.p_parse_loop:
    movzx edx, byte [rsi]
    test dl, dl
    jz .p_finish

    cmp dl, '.'
    je .p_handle_dot

    cmp dl, '0'
    jb .p_err
    cmp dl, '9'
    ja .p_err

    sub dl, '0'
    test r8d, r8d
    jnz .p_frac_digit

    ; whole digit: HACK rax = rax * 10
    lea rax, [rax + rax * 4]
    add rax, rax
    movzx rdx, dl
    add rax, rdx
    inc r10d
    inc rsi
    jmp .p_parse_loop

.p_handle_dot:
    test r8d, r8d
    jnz .p_err                  ; bawal 2 dots
    mov r8d, 1                  ; saw_dot = 1
    inc rsi
    jmp .p_parse_loop

.p_frac_digit:
    cmp r9d, 0
    jne .p_second_frac

    ; 1st decimal digit (tenths -> x10): HACK edx = edx * 10
    movzx edx, dl
    lea edx, [rdx + rdx * 4]
    add edx, edx
    mov ebx, edx
    inc r9d
    inc rsi
    jmp .p_parse_loop

.p_second_frac:
    cmp r9d, 1
    jne .p_ignore_more_frac
    ; 2nd decimal digit (hundredths -> +x)
    movzx edx, dl
    add ebx, edx
    inc r9d
    inc rsi
    jmp .p_parse_loop

.p_ignore_more_frac:
    inc rsi                     ; ignore na 3rd+ decimal digits
    jmp .p_parse_loop

.p_finish:
    ; make sure may kahit 1 digit
    mov edx, r10d
    add edx, r9d
    jz .p_err

    ; HACK: whole * 100 = ((rax * 5) * 5) * 4 gamit 2 LEAs + SHL
    lea rax, [rax + rax * 4]    ; * 5
    lea rax, [rax + rax * 4]    ; * 25
    shl rax, 2                  ; * 100
    movsxd rbx, ebx
    add rax, rbx

    test rax, rax
    jle .p_err                  ; bawal <= 0

    xor edx, edx                ; ok
    jmp .p_exit

.p_err:
    mov edx, 1                  ; error

.p_exit:
    add rsp, 32
    pop rdi
    pop rsi
    pop rbx
    ret

; ------------------------------------------------------------------------------
; register_appliance: [1] add bagong appliance + validate inputs
; HACK: LEA+SHL sa 72-byte record offset (walang imul)
; ------------------------------------------------------------------------------
register_appliance:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    sub rsp, 40

    lea rcx, [hdr_register]
    call printf

    ; 1. check kung puno na yung table
    mov rax, [appliance_count]
    cmp rax, MAX_RECORDS
    jl .has_space
    lea rcx, [str_full_db]
    call printf
    jmp .reg_ret

.has_space:
    ; 2. ask appliance name
.prompt_name_loop:
    lea rcx, [prompt_name]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .reg_ret
    test rax, rax
    jnz .name_ok
    lea rcx, [err_empty_name]
    call printf
    jmp .prompt_name_loop

.name_ok:
    ; copy max 31 chars sa temp_name
    lea rsi, [line_buf]
    lea rdi, [temp_name]
    mov ecx, NAME_LEN - 1
.copy_n:
    lodsb
    test al, al
    jz .end_copy_n
    stosb
    loop .copy_n
.end_copy_n:
    xor al, al
    stosb

    ; 3. ask wattage
.prompt_watt_loop:
    lea rcx, [prompt_watt]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .reg_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .err_watt_nan

    cmp rax, 1
    jl .err_watt_val
    cmp rax, 100000
    jg .err_watt_val
    mov r12, rax                ; r12 = valid wattage
    jmp .prompt_hours_loop

.err_watt_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_watt_loop

.err_watt_val:
    lea rcx, [err_watt_range]
    call printf
    jmp .prompt_watt_loop

    ; 4. ask daily hours
.prompt_hours_loop:
    lea rcx, [prompt_hours]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .reg_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .err_hour_nan

    cmp rax, 1
    jl .err_hour_val
    cmp rax, 24
    jg .err_hour_val
    mov r13, rax                ; r13 = valid hours
    jmp .store_record

.err_hour_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_hours_loop

.err_hour_val:
    lea rcx, [err_hour_range]
    call printf
    jmp .prompt_hours_loop

    ; 5. save na sa appliance_table
.store_record:
    ; HACK: r14 = count * 72 = (count * 9) * 8 gamit LEA + SHL (2 cycles)
    mov rax, [appliance_count]
    lea r14, [rax + rax * 8]
    shl r14, 3
    lea rdi, [appliance_table]
    add rdi, r14

    ; save ID
    mov rax, [next_id]
    mov [rdi + OFFSET_ID], rax
    inc qword [next_id]

    ; save name (32 bytes)
    lea rsi, [temp_name]
    lea rdx, [rdi + OFFSET_NAME]
    mov ecx, NAME_LEN
.copy_rec_name:
    mov al, [rsi]
    mov [rdx], al
    inc rsi
    inc rdx
    dec ecx
    jnz .copy_rec_name

    ; save wattage & hours
    mov [rdi + OFFSET_WATT], r12
    mov [rdi + OFFSET_HOURS], r13

    ; zero out padding para malinis
    mov qword [rdi + OFFSET_PAD], 0
    mov qword [rdi + OFFSET_PAD + 8], 0

    inc qword [appliance_count]

    ; print success msg
    lea rcx, [msg_reg_success]
    lea rdx, [rdi + OFFSET_NAME]
    mov r8, [rdi + OFFSET_ID]
    call printf

.reg_ret:
    add rsp, 40
    pop r14
    pop r13
    pop r12
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; view_appliances: [2] list lahat ng registered appliances sa table
; HACK: LEA+SHL sa 72-byte indexing
; ------------------------------------------------------------------------------
view_appliances:
    push rbp
    mov rbp, rsp
    push rbx
    push rsi
    sub rsp, 48

    lea rcx, [hdr_view]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_appliances

    lea rcx, [str_empty_db]
    call printf
    jmp .view_ret

.has_appliances:
    lea rcx, [tbl_view_hdr]
    call printf

    xor ebx, ebx                ; loop counter (0..count-1)
.row_loop:
    cmp rbx, [appliance_count]
    jge .done_rows

    ; HACK: rax = rbx * 72 via (rbx * 9) * 8
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    lea rcx, [tbl_view_row]
    mov rdx, [rsi + OFFSET_ID]
    lea r8, [rsi + OFFSET_NAME]
    mov r9, [rsi + OFFSET_WATT]
    mov rax, [rsi + OFFSET_HOURS]
    mov [rsp + 32], rax         ; 5th arg sa stack (Win64 ABI)
    call printf

    inc rbx
    jmp .row_loop

.done_rows:
    lea rcx, [tbl_view_ftr]
    mov rdx, [appliance_count]
    call printf

.view_ret:
    add rsp, 48
    pop rsi
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; update_appliance: [3] edit details ng existing appliance
; ------------------------------------------------------------------------------
update_appliance:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 48

    lea rcx, [hdr_update]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .upd_ret

.has_records:
    lea rcx, [prompt_upd_id]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .upd_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .upd_not_found

    ; hanapin ID sa appliance_table
    mov r12, rax                ; target ID
    call find_appliance_by_id   ; RDI = record ptr, RAX = index (or RDI=0 pag wala)
    test rdi, rdi
    jz .upd_not_found

    mov r14, rdi                ; r14 = record ptr

    ; pakita muna current details
    lea rcx, [info_curr_vals]
    mov rdx, [r14 + OFFSET_ID]
    lea r8, [r14 + OFFSET_NAME]
    mov r9, [r14 + OFFSET_WATT]
    mov rax, [r14 + OFFSET_HOURS]
    mov [rsp + 32], rax
    call printf

    ; ask bagong name
.prompt_new_name:
    lea rcx, [prompt_name]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .upd_ret
    test rax, rax
    jnz .new_name_ok
    lea rcx, [err_empty_name]
    call printf
    jmp .prompt_new_name

.new_name_ok:
    ; copy new name sa record
    lea rsi, [line_buf]
    lea rdi, [r14 + OFFSET_NAME]
    mov ecx, NAME_LEN - 1
.copy_upd_name:
    lodsb
    test al, al
    jz .end_upd_copy
    stosb
    loop .copy_upd_name
.end_upd_copy:
    xor al, al
    stosb

    ; ask bagong wattage
.prompt_new_watt:
    lea rcx, [prompt_watt]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .upd_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .err_upd_watt_nan

    cmp rax, 1
    jl .err_upd_watt_val
    cmp rax, 100000
    jg .err_upd_watt_val
    mov [r14 + OFFSET_WATT], rax
    jmp .prompt_new_hours

.err_upd_watt_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_new_watt

.err_upd_watt_val:
    lea rcx, [err_watt_range]
    call printf
    jmp .prompt_new_watt

    ; ask bagong hours
.prompt_new_hours:
    lea rcx, [prompt_hours]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .upd_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .err_upd_hour_nan

    cmp rax, 1
    jl .err_upd_hour_val
    cmp rax, 24
    jg .err_upd_hour_val
    mov [r14 + OFFSET_HOURS], rax
    jmp .upd_success

.err_upd_hour_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_new_hours

.err_upd_hour_val:
    lea rcx, [err_hour_range]
    call printf
    jmp .prompt_new_hours

.upd_success:
    lea rcx, [msg_upd_success]
    mov rdx, [r14 + OFFSET_ID]
    call printf
    jmp .upd_ret

.upd_not_found:
    lea rcx, [err_id_notfound]
    mov rdx, r12
    call printf

.upd_ret:
    add rsp, 48
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; delete_appliance: [4] delete record tapos shift pakaliwa yung natira
; HACK: LEA+SHL sa 72-byte offset + REP MOVSB block copy
; ------------------------------------------------------------------------------
delete_appliance:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push rsi
    push rdi
    sub rsp, 40                 ; 6 pushes (48) + 40 = 88 -> 8 - 88 = -80 (16-byte aligned)

    lea rcx, [hdr_delete]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .del_ret

.has_records:
    lea rcx, [prompt_del_id]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .del_ret
    lea rcx, [line_buf]
    call parse_uint
    test rdx, rdx
    jnz .del_not_found

    mov r12, rax                ; target ID
    call find_appliance_by_id   ; RDI = record ptr, RAX = index (0..count-1)
    test rdi, rdi
    jz .del_not_found

    ; save muna name & ID para sa confirmation msg mamaya
    lea rcx, [rdi + OFFSET_NAME]
    lea rdx, [temp_name]
    mov r13, rax                ; r13 = index ng ide-delete

    ; copy name to temp_name
    mov ebx, NAME_LEN
.save_name_loop:
    mov al, [rcx]
    mov [rdx], al
    inc rcx
    inc rdx
    dec ebx
    jnz .save_name_loop

    ; shift pakaliwa yung mga kasunod: from (r13 + 1) hanggang dulo
    mov rbx, r13                ; rbx = dest index
.shift_loop:
    mov rax, rbx
    inc rax                     ; rax = src index
    cmp rax, [appliance_count]
    jge .done_shifting

    ; HACK: rdi = rbx * 72 via (rbx * 9) * 8
    lea rdi, [rbx + rbx * 8]
    shl rdi, 3
    lea rdx, [appliance_table]
    add rdi, rdx                ; dest ptr

    ; HACK: rsi = rax * 72 via (rax * 9) * 8
    lea rsi, [rax + rax * 8]
    shl rsi, 3
    add rsi, rdx                ; src ptr

    ; copy 72 bytes gamit REP MOVSB
    cld
    mov ecx, RECORD_SIZE
    rep movsb

    inc rbx
    jmp .shift_loop

.done_shifting:
    dec qword [appliance_count]

    lea rcx, [msg_del_success]
    mov rdx, r12
    lea r8, [temp_name]
    call printf
    jmp .del_ret

.del_not_found:
    lea rcx, [err_id_notfound]
    mov rdx, r12
    call printf

.del_ret:
    add rsp, 40
    pop rdi
    pop rsi
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; find_appliance_by_id: linear search ng ID sa R12
; HACK: LEA+SHL sa 72-byte offset
; returns RDI = record ptr, RAX = index, or RDI = 0 pag wala
; ------------------------------------------------------------------------------
find_appliance_by_id:
    xor eax, eax                ; index = 0
.search_loop:
    cmp rax, [appliance_count]
    jge .not_found

    ; HACK: rdi = rax * 72 via (rax * 9) * 8
    lea rdi, [rax + rax * 8]
    shl rdi, 3
    lea rdx, [appliance_table]
    add rdi, rdx
    cmp [rdi + OFFSET_ID], r12
    je .found

    inc rax
    jmp .search_loop

.found:
    ret

.not_found:
    xor edi, edi
    ret

; ------------------------------------------------------------------------------
; calculate_consumption: [5] compute daily & monthly kWh (hundredths para no float)
; HACK: fast_divmod10 & fast_divmod100 (0 DIV cycles)
; Formula:
;   Daily kWh (hundredths)   = (W * H) / 10
;   Monthly kWh (hundredths) = Daily * 30 days
; ------------------------------------------------------------------------------
calculate_consumption:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; 6 pushes (48) + 72 = 120 -> 8 - 120 = -112 (16-byte aligned)

    lea rcx, [hdr_consumption]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .cons_ret

.has_records:
    lea rcx, [tbl_cons_hdr]
    call printf

    xor ebx, ebx                ; index
    xor r14, r14                ; total daily kWh (hundredths)
    xor r15, r15                ; total monthly kWh (hundredths)

.cons_loop:
    cmp rbx, [appliance_count]
    jge .cons_done

    ; HACK: rax = rbx * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    ; HACK: Daily hundredths = (W * H) / 10 via fast_divmod10
    mov rax, [rsi + OFFSET_WATT]
    imul rax, [rsi + OFFSET_HOURS]
    call fast_divmod10
    mov r12, rax                ; r12 = daily kWh hundredths
    add r14, r12

    ; HACK: Monthly hundredths = daily * 30 via ((daily * 3) * 5) * 2 (0 IMUL)
    lea rax, [r12 + r12 * 2]    ; * 3
    lea rax, [rax + rax * 4]    ; * 15
    add rax, rax                ; * 30
    mov r13, rax                ; r13 = monthly kWh hundredths
    add r15, r13

    ; HACK: split monthly via fast_divmod100
    mov rax, r13
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg: monthly whole
    mov [rsp + 48], rdx         ; 7th arg: monthly frac

    ; HACK: split daily via fast_divmod100
    mov rax, r12
    call fast_divmod100
    mov r9, rax                 ; 4th arg: daily whole
    mov [rsp + 32], rdx         ; 5th arg: daily frac

    lea rcx, [tbl_cons_row]     ; 1st arg: fmt
    mov rdx, [rsi + OFFSET_ID]  ; 2nd arg: ID
    lea r8, [rsi + OFFSET_NAME] ; 3rd arg: Name
    call printf

    inc rbx
    jmp .cons_loop

.cons_done:
    ; HACK: split total monthly via fast_divmod100
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; save total monthly whole
    mov [rsp + 32], rdx         ; 5th arg: total monthly frac

    ; HACK: split total daily via fast_divmod100
    mov rax, r14
    call fast_divmod100
    mov r12, rax                ; total daily whole
    mov r13, rdx                ; total daily frac

    lea rcx, [tbl_cons_ftr]
    mov rdx, r12                ; 2nd arg: total daily whole
    mov r8, r13                 ; 3rd arg: total daily frac
    mov r9, [rsp + 40]          ; 4th arg: total monthly whole
    call printf

.cons_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; calculate_bill: [6] estimate monthly bill in PHP
; HACK: fast_divmod10 & fast_divmod100 (0 DIV cycles)
; Cost (hundredths) = (Monthly kWh hundredths * Rate hundredths) / 100
; ------------------------------------------------------------------------------
calculate_bill:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; 6 pushes (48) + 72 = 120 -> 8 - 120 = -112 (16-byte aligned)

    lea rcx, [hdr_bill]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .bill_ret

.has_records:
.prompt_rate_loop:
    lea rcx, [prompt_rate]
    call printf
    call flush_stdout
    call read_line
    cmp rax, -1
    je .bill_ret
    lea rcx, [line_buf]
    call parse_rate_fixed_point
    test rdx, rdx
    jnz .err_rate

    mov r12, rax                ; r12 = rate in hundredths (hal. 12.00 -> 1200)
    jmp .render_bill

.err_rate:
    lea rcx, [err_rate_range]
    call printf
    jmp .prompt_rate_loop

.render_bill:
    ; HACK: split rate via fast_divmod100 + print header
    mov rax, r12
    call fast_divmod100
    mov r8, rdx                 ; 3rd arg: rate frac
    mov rdx, rax                ; 2nd arg: rate whole
    lea rcx, [tbl_bill_hdr]
    call printf

    xor ebx, ebx                ; index
    xor r14, r14                ; grand total cost in centavos

.bill_loop:
    cmp rbx, [appliance_count]
    jge .bill_done

    ; HACK: rax = rbx * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    ; HACK: Monthly kWh hundredths = ((W * H) / 10) * 30
    mov rax, [rsi + OFFSET_WATT]
    imul rax, [rsi + OFFSET_HOURS]
    call fast_divmod10
    lea rax, [rax + rax * 2]    ; * 3
    lea rax, [rax + rax * 4]    ; * 15
    add rax, rax                ; * 30
    mov r13, rax                ; r13 = monthly kWh hundredths

    ; HACK: Cost hundredths = (monthly * rate) / 100 via fast_divmod100
    mov rax, r13
    imul rax, r12
    call fast_divmod100
    mov r15, rax                ; r15 = appliance cost (centavos)
    add r14, r15

    ; HACK: split cost (pesos + centavos) via fast_divmod100
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg: cost whole
    mov [rsp + 48], rdx         ; 7th arg: cost frac

    ; HACK: split monthly kWh via fast_divmod100
    mov rax, r13
    call fast_divmod100
    mov r9, rax                 ; 4th arg: monthly kWh whole
    mov [rsp + 32], rdx         ; 5th arg: monthly kWh frac

    lea rcx, [tbl_bill_row]
    mov rdx, [rsi + OFFSET_ID]
    lea r8, [rsi + OFFSET_NAME]
    call printf

    inc rbx
    jmp .bill_loop

.bill_done:
    ; HACK: split grand total via fast_divmod100
    mov rax, r14
    call fast_divmod100
    mov r8, rdx                 ; 3rd arg: total frac
    mov rdx, rax                ; 2nd arg: total whole
    lea rcx, [tbl_bill_ftr]
    call printf

.bill_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; energy_ranking: [7] sort appliances descending by monthly kWh
; HACKS:
; 1. CMOVG sa selection sort (branchless -> iwas pipeline stalls)
; 2. fast_divmod10 & fast_divmod100 (0 DIV cycles)
; ------------------------------------------------------------------------------
energy_ranking:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; 6 pushes (48) + 72 = 120 -> 8 - 120 = -112 (16-byte aligned)

    lea rcx, [hdr_ranking]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .rank_ret

.has_records:
    ; 1. fill rank_indices & rank_kwh + sum grand total
    xor ebx, ebx
    xor r14, r14                ; grand total monthly kWh
    lea r10, [rank_indices]
    lea r11, [rank_kwh]

.pop_loop:
    cmp rbx, [appliance_count]
    jge .done_pop

    ; HACK: rax = rbx * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    ; Monthly kWh = ((W * H) / 10) * 30
    mov rax, [rsi + OFFSET_WATT]
    imul rax, [rsi + OFFSET_HOURS]
    call fast_divmod10
    lea rax, [rax + rax * 2]
    lea rax, [rax + rax * 4]
    add rax, rax

    mov [r10 + rbx * 8], rbx
    mov [r11 + rbx * 8], rax
    add r14, rax

    inc rbx
    jmp .pop_loop

.done_pop:
    ; 2. selection sort pababa by rank_kwh
    xor ebx, ebx                ; i = 0
    lea r10, [rank_indices]
    lea r11, [rank_kwh]

.sort_outer:
    mov rax, [appliance_count]
    dec rax
    cmp rbx, rax
    jge .sort_done

    mov r12, rbx                ; max_idx = i
    mov r13, rbx
    inc r13                     ; j = i + 1

.sort_inner:
    cmp r13, [appliance_count]
    jge .swap_check

    ; HACK: branchless max tracking gamit CMOVG (no jump = no branch mispredict)
    mov rax, [r11 + r13 * 8]
    cmp rax, [r11 + r12 * 8]
    cmovg r12, r13              ; pag rank_kwh[j] > rank_kwh[max_idx], update max_idx

    inc r13
    jmp .sort_inner

.swap_check:
    cmp r12, rbx
    je .next_outer

    ; swap rank_kwh[i] & rank_kwh[max_idx]
    mov rax, [r11 + rbx * 8]
    mov rdx, [r11 + r12 * 8]
    mov [r11 + rbx * 8], rdx
    mov [r11 + r12 * 8], rax

    ; swap rank_indices[i] & rank_indices[max_idx]
    mov rax, [r10 + rbx * 8]
    mov rdx, [r10 + r12 * 8]
    mov [r10 + rbx * 8], rdx
    mov [r10 + r12 * 8], rax

.next_outer:
    inc rbx
    jmp .sort_outer

.sort_done:
    ; 3. print ranked table
    lea rcx, [tbl_rank_hdr]
    call printf

    xor ebx, ebx                ; rank counter (0..count-1)

.print_rank_loop:
    cmp rbx, [appliance_count]
    jge .print_rank_done

    lea r10, [rank_indices]
    lea r11, [rank_kwh]
    mov r12, [r10 + rbx * 8]     ; original record index
    mov r13, [r11 + rbx * 8]     ; monthly kWh hundredths

    ; HACK: rax = r12 * 72
    lea rax, [r12 + r12 * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    ; % share: (monthly_kwh * 10000) / total_kwh -> percent sa hundredths
    xor r15, r15
    test r14, r14
    jz .pct_zero
    mov rax, r13
    imul rax, 10000
    xor edx, edx
    div r14
    mov r15, rax                ; r15 = percent in hundredths
.pct_zero:

    ; HACK: split share percent via fast_divmod100
    mov rax, r15
    call fast_divmod100
    mov [rsp + 48], rax         ; 7th arg: percent whole
    mov [rsp + 56], rdx         ; 8th arg: percent frac

    ; HACK: split monthly kWh via fast_divmod100
    mov rax, r13
    call fast_divmod100
    mov [rsp + 32], rax         ; 5th arg: monthly kWh whole
    mov [rsp + 40], rdx         ; 6th arg: monthly kWh frac

    lea rcx, [tbl_rank_row]
    lea rdx, [rbx + 1]          ; HACK: LEA pang 1-based rank nang di ginagalaw rbx
    mov r8, [rsi + OFFSET_ID]   ; 3rd arg: ID
    lea r9, [rsi + OFFSET_NAME] ; 4th arg: Name
    call printf

    inc rbx
    jmp .print_rank_loop

.print_rank_done:
    lea rcx, [tbl_rank_ftr]
    call printf

    ; highlight #1 top consumer
    lea r10, [rank_indices]
    lea r11, [rank_kwh]
    mov r12, [r10]              ; top record index
    ; HACK: rax = r12 * 72
    lea rax, [r12 + r12 * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax
    mov r13, [r11]              ; top kWh hundredths

    ; % share ng top 1
    xor r15, r15
    test r14, r14
    jz .top_pct_zero
    mov rax, r13
    imul rax, 10000
    xor edx, edx
    div r14
    mov r15, rax
.top_pct_zero:

    ; HACK: split top % via fast_divmod100
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg: pct whole
    mov [rsp + 48], rdx         ; 7th arg: pct frac

    ; HACK: split top monthly kWh via fast_divmod100
    mov rax, r13
    call fast_divmod100
    mov r9, rax                 ; 4th arg: monthly whole
    mov [rsp + 32], rdx         ; 5th arg: monthly frac

    lea rcx, [msg_top_consumer_str]
    lea rdx, [rsi + OFFSET_NAME]
    mov r8, [rsi + OFFSET_ID]
    call printf

.rank_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ------------------------------------------------------------------------------
; energy_recommendations: [8] rule-based tips per appliance
; HACK: fast_divmod10 & fast_divmod100 (0 DIV cycles)
; ------------------------------------------------------------------------------
energy_recommendations:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; 6 pushes (48) + 72 = 120 -> 8 - 120 = -112 (16-byte aligned)

    lea rcx, [hdr_recommend]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .rec_ret

.has_records:
    xor ebx, ebx                ; record index

.rec_loop:
    cmp rbx, [appliance_count]
    jge .rec_general

    ; HACK: rax = rbx * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    mov r12, [rsi + OFFSET_WATT]
    mov r13, [rsi + OFFSET_HOURS]

    ; HACK: Monthly kWh = ((W * H) / 10) * 30
    mov rax, r12
    imul rax, r13
    call fast_divmod10
    lea rax, [rax + rax * 2]
    lea rax, [rax + rax * 4]
    add rax, rax
    mov r14, rax                ; r14 = monthly kWh hundredths

    ; HACK: print device subheader via fast_divmod100
    mov rax, r14
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg: monthly whole
    mov [rsp + 48], rdx         ; 7th arg: monthly frac
    mov [rsp + 32], r13         ; 5th arg: hours

    lea rcx, [rec_app_hdr]
    mov rdx, [rsi + OFFSET_ID]  ; 2nd arg: ID
    lea r8, [rsi + OFFSET_NAME] ; 3rd arg: Name
    mov r9, r12                 ; 4th arg: wattage
    call printf

    ; Check A: mataas wattage (> 1000 W)
    cmp r12, 1000
    jbe .chk_hours
    lea rcx, [rec_high_watt]
    call printf

.chk_hours:
    ; Check B: matagal gamit (> 12 hrs/day)
    cmp r13, 12
    jbe .chk_monthly
    lea rcx, [rec_long_hours]
    call printf

.chk_monthly:
    ; Check C: usage tiers
    ; High: > 100.00 kWh (10000)
    ; Moderate: 50.00 - 100.00 kWh (5000 - 10000)
    ; Low: < 50.00 kWh (< 5000)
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

.chk_low:
    lea rcx, [rec_low_cons]
    call printf

.next_app:
    inc rbx
    jmp .rec_loop

.rec_general:
    lea rcx, [general_tips]
    call printf

.rec_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

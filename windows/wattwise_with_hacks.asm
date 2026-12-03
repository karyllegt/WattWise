; =====================================================
; WATTWISE - ELECTRICITY TRACKER (CPU HACKS EDITION)
; NASM x64 Windows (links w/ gcc)
; MGA HACKS NA NILAGAY PARA SA BONUS:
; - fast_divmod10 / fast_divmod100 (magic number para walang div)
; - lea pang multiply (x10, x100, x30, x72)
; - cmov sa sorting para walang branch jump
; - rep movsb pang shift sa delete
; =====================================================

default rel
bits 64

; -----------------------------------------------------
; C FUNCTIONS NA GAGAMITIN (PRINTF, GETCHAR, ATBP)
; -----------------------------------------------------
extern printf
extern getchar
extern puts
extern fflush
extern exit

; -----------------------------------------------------
; MGA CONSTANTS
; -----------------------------------------------------
RECORD_SIZE     equ 72          ; 72 BYTES BAWAT RECORD
MAX_RECORDS     equ 20          ; MAX 20 LANG PWEDE
NAME_LEN        equ 32          ; MAX 31 CHARS + NULL TERMINATOR

; OFFSETS SA LOOB NG RECORD STRUCT
OFFSET_ID       equ 0           ; 8 bytes
OFFSET_NAME     equ 8           ; 32 bytes string
OFFSET_WATT     equ 40          ; 8 bytes
OFFSET_HOURS    equ 48          ; 8 bytes
OFFSET_PAD      equ 56          ; PADDING LANG TO (16 bytes)

section .data
    ; BILANG NG MGA NAKALAGAY AT NEXT ID
    appliance_count dq 0
    next_id         dq 1

    ; MGA MENU AT BANNER STRINGS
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

    ; STRINGS PARA SA REGISTER
    hdr_register    db 10, ">>> [1] REGISTER NEW APPLIANCE <<<", 10, 0
    prompt_name     db "Enter appliance name: ", 0
    prompt_watt     db "Enter rated wattage (Watts, 1 - 100000): ", 0
    prompt_hours    db "Enter daily operating hours (1 - 24): ", 0
    err_empty_name  db "[!] Error: Appliance name cannot be blank.", 10, 0
    err_invalid_num db "[!] Error: Invalid numeric input. Please enter a valid positive number.", 10, 0
    err_watt_range  db "[!] Error: Wattage must be between 1 and 100,000 W.", 10, 0
    err_hour_range  db "[!] Error: Daily operating hours must be between 1 and 24 hours.", 10, 0
    msg_reg_success db 10, "[+] Appliance '%s' successfully registered with ID #%lld!", 10, 0

    ; STRINGS PARA SA VIEW TABLE
    hdr_view        db 10, ">>> [2] REGISTERED APPLIANCES <<<", 10, 0
    tbl_view_hdr    db "+------+------------------------+--------------+-----------------+", 10, \
                       "| ID   | Appliance Name         | Wattage (W)  | Daily Hours (h) |", 10, \
                       "+------+------------------------+--------------+-----------------+", 10, 0
    tbl_view_row    db "| %-4lld | %-22.22s | %12lld | %15lld |", 10, 0
    tbl_view_ftr    db "+------+------------------------+--------------+-----------------+", 10, \
                       "Total Appliances: %lld", 10, 0

    ; STRINGS PARA SA UPDATE
    hdr_update      db 10, ">>> [3] UPDATE APPLIANCE <<<", 10, 0
    prompt_upd_id   db "Enter Appliance ID to update: ", 0
    err_id_notfound db "[!] Error: Appliance with ID #%lld does not exist.", 10, 0
    info_curr_vals  db 10, "Current details for Appliance #%lld:", 10, \
                           "  Name:  %s", 10, \
                           "  Power: %lld W", 10, \
                           "  Hours: %lld hrs/day", 10, 10, \
                           "Enter updated values:", 10, 0
    msg_upd_success db 10, "[+] Appliance #%lld successfully updated!", 10, 0

    ; STRINGS PARA SA DELETE
    hdr_delete      db 10, ">>> [4] DELETE APPLIANCE <<<", 10, 0
    prompt_del_id   db "Enter Appliance ID to delete: ", 0
    msg_del_success db 10, "[+] Appliance #%lld ('%s') successfully deleted.", 10, 0

    ; STRINGS PARA SA KWH CONSUMPTION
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

    ; STRINGS PARA SA BILLING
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

    ; STRINGS PARA SA RANKING
    hdr_ranking     db 10, ">>> [7] ENERGY CONSUMPTION RANKING <<<", 10, \
                           "Appliances sorted from highest to lowest energy consumption.", 10, 0
    tbl_rank_hdr    db "+------+------+------------------------+-------------------+----------------+", 10, \
                       "| Rank | ID   | Appliance Name         | Monthly Usage     | Share of Total |", 10, \
                       "+------+------+------------------------+-------------------+----------------+", 10, 0
    tbl_rank_row    db "| #%-3lld | %-4lld | %-22.22s | %10lld.%02lld kWh | %10lld.%02lld%% |", 10, 0
    tbl_rank_ftr    db "+------+------+------------------------+-------------------+----------------+", 10, 0
    msg_top_consumer_str db 10, "[*] HIGHEST CONSUMER: '%s' (ID #%lld) uses %lld.%02lld kWh/month (%lld.%02lld%% of household total)", 10, 0

    ; STRINGS PARA SA RECOMMENDATIONS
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
    ; STORAGE NG 20 APPLIANCES SA MEMORY (WALANG FILE SAVING)
    appliance_table resb (MAX_RECORDS * RECORD_SIZE)

    ; BUFFER PARA SA INPUT NG USER
    line_buf        resb 128
    temp_name       resb NAME_LEN

    ; ARRAYS PARA SA SORTING / RANKING
    rank_indices    resq MAX_RECORDS    ; index ng record
    rank_kwh        resq MAX_RECORDS    ; monthly kWh (x100 para walang float)

; -----------------------------------------------------
; DITO NA YUNG CODE
; -----------------------------------------------------
section .text
global main

; -----------------------------------------------------
; FAST DIVMOD BY 10 (MAGIC NUMBER PARA IWAS DIV)
; -----------------------------------------------------
; magic multiplier imbes na mabagal na div
; input: RAX = number
; output: RAX = quotient, RDX = remainder
; di gagalawin ibang registers maliban sa RAX at RDX
fast_divmod10:
    push rbx
    push rcx
    mov rbx, rax                ; save N muna sa rbx
    mov rcx, 0xCCCCCCCCCCCCCCCD
    mul rcx                     ; magic multiply
    shr rdx, 3                  ; RDX = quotient
; kunin remainder: N - (q * 10) gamit lea
    lea rax, [rdx + rdx * 4]
    add rax, rax
    sub rbx, rax                ; remainder
    mov rax, rdx                ; balik quotient sa RAX
    mov rdx, rbx                ; balik remainder sa RDX
    pop rcx
    pop rbx
    ret

; -----------------------------------------------------
; FAST DIVMOD BY 10 (MAGIC NUMBER PARA IWAS DIV)
; -----------------------------------------------------
; magic multiplier imbes na mabagal na div
; input: RAX = number
; output: RAX = quotient, RDX = remainder
; di gagalawin ibang registers maliban sa RAX at RDX
fast_divmod100:
    push rbx
    push rcx
    mov rbx, rax                ; save N muna sa rbx
    shr rax, 2                  ; shift right 2 muna
    mov rcx, 0x28F5C28F5C28F5C3
    mul rcx                     ; magic multiply
    shr rdx, 2                  ; RDX = quotient
; kunin remainder: N - (q * 10) gamit lea
    lea rax, [rdx + rdx * 4]    ; q * 5
    lea rax, [rax + rax * 4]    ; q * 25
    shl rax, 2                  ; q * 100
    sub rbx, rax                ; remainder
    mov rax, rdx                ; balik quotient sa RAX
    mov rdx, rbx                ; balik remainder sa RDX
    pop rcx
    pop rbx
    ret

; -----------------------------------------------------
; FLUSH STDOUT PARA LUMABAS AGAD SA SCREEN
; -----------------------------------------------------
flush_stdout:
    sub rsp, 40
    xor ecx, ecx
    call fflush
    add rsp, 40
    ret

; -----------------------------------------------------
; MAIN LOOP NG PROGRAM
; -----------------------------------------------------
main:
    push rbp
    mov rbp, rsp
    sub rsp, 48                 ; shadow space + align stack

.main_loop:
    call display_menu
    call read_line              ; basahin input ng user
    cmp rax, -1
    je .opt9                    ; pag EOF exit na

    ; KUNIN FIRST CHAR NG CHOICE
    lea rsi, [line_buf]
    movzx eax, byte [rsi]
    test al, al
    jz .invalid_option

    ; CHECK KUNG SOBRA SA ISANG CHAR TINYPE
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

; -----------------------------------------------------
; DISPLAY NG MAIN MENU
; -----------------------------------------------------
display_menu:
    sub rsp, 40
    lea rcx, [title_banner]
    call printf
    lea rcx, [menu_text]
    call printf
    call flush_stdout
    add rsp, 40
    ret

; -----------------------------------------------------
; PAUSE MUNA HANGGANG MAG ENTER
; -----------------------------------------------------
wait_for_enter:
    sub rsp, 40
    lea rcx, [str_press_enter]
    call printf
    call flush_stdout
    call read_line
    add rsp, 40
    ret

; -----------------------------------------------------
; READ_LINE - BASA NG INPUT GAMIT GETCHAR
; tinatanggal din yung spaces sa dulo at \r\n
; balik sa RAX: length ng string, -1 pag EOF
; -----------------------------------------------------
read_line:
    push rbx
    push rdi
    push rsi
    sub rsp, 32

    lea rdi, [line_buf]
    xor ebx, ebx                ; bilang ng chars

.rl_loop:
    call getchar
    cmp eax, -1                 ; end of file
    je .rl_eof
    cmp eax, 10                 ; newline
    je .rl_done
    cmp eax, 13                 ; carriage return
    je .rl_loop

    cmp ebx, 126                ; wag lumagpas sa buffer
    jge .rl_loop                ; tapon na pag sobra
    mov byte [rdi + rbx], al
    inc ebx
    jmp .rl_loop

.rl_eof:
    test ebx, ebx
    jnz .rl_done                ; may nabasa na kaya tapusin na
    mov rax, -1                 ; balik -1
    jmp .rl_ret

.rl_done:
    mov byte [rdi + rbx], 0     ; lagay null terminator

    ; TANGGALIN MGA SPACE SA DULO
.trim_trailing:
    test ebx, ebx
    jz .done_trim
    dec ebx
    movzx edx, byte [rdi + rbx]
    cmp dl, ' '
    je .cut_char
    cmp dl, 9                   ; tab char
    je .cut_char
    inc ebx                     ; balik sa tamang count
    jmp .done_trim
.cut_char:
    mov byte [rdi + rbx], 0
    jmp .trim_trailing

.done_trim:
    mov rax, rbx                ; RAX = length

.rl_ret:
    add rsp, 32
    pop rsi
    pop rdi
    pop rbx
    ret

; -----------------------------------------------------
; PARSE_UINT - STRING TO INT
; lea+add gamit para x10 walang imul
; RAX = number, RDX = 0 pag ok / 1 pag error
; -----------------------------------------------------
parse_uint:
    xor rax, rax                ; sagot dito
    xor r8, r8                  ; ilang digits
    mov r9, rcx                 ; pointer sa string

    ; SKIP SPACES SA UNAHAN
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
    jz .fail                    ; walang laman!

.loop:
    movzx edx, byte [r9]
    test dl, dl
    jz .success
    cmp dl, '0'
    jb .fail
    cmp dl, '9'
    ja .fail

    sub dl, '0'
; rax * 10 gamit lea (mas mabilis sa imul)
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
    xor edx, edx                ; ok = 0
    ret

.fail:
    mov edx, 1                  ; error = 1
    ret

; -----------------------------------------------------
; PARSE RATE (E.G. 12.50 -> 1250)
; lea + shift para x10 at x100
; RAX = number, RDX = 0 pag ok / 1 pag error
; -----------------------------------------------------
parse_rate_fixed_point:
    push rbx
    push rsi
    push rdi
    sub rsp, 32

    mov rsi, rcx
    xor eax, eax                ; whole number part
    xor ebx, ebx                ; decimal part x100
    xor r8d, r8d                ; kung may tuldok na
    xor r9d, r9d                ; bilang ng decimal digits
    xor r10d, r10d              ; bilang ng whole digits

    ; SKIP SPACES SA UNAHAN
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

; whole digit * 10
    lea rax, [rax + rax * 4]
    add rax, rax
    movzx rdx, dl
    add rax, rdx
    inc r10d
    inc rsi
    jmp .p_parse_loop

.p_handle_dot:
    test r8d, r8d
    jnz .p_err                  ; BAWAL DALAWANG TULDOK
    mov r8d, 1                  ; may dot na
    inc rsi
    jmp .p_parse_loop

.p_frac_digit:
    cmp r9d, 0
    jne .p_second_frac

; tenths digit * 10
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
    ; second fractional digit (hundredths -> +x)
    movzx edx, dl
    add ebx, edx
    inc r9d
    inc rsi
    jmp .p_parse_loop

.p_ignore_more_frac:
    inc rsi                     ; wag na pansinin pag 3rd decimal na
    jmp .p_parse_loop

.p_finish:
    ; CHECK KUNG MAY TINYPE NA DIGIT
    mov edx, r10d
    add edx, r9d
    jz .p_err

; whole * 100 gamit lea + shl
    lea rax, [rax + rax * 4]    ; rax = rax * 5
    lea rax, [rax + rax * 4]    ; rax = rax * 25
    shl rax, 2                  ; rax = rax * 100
    movsxd rbx, ebx
    add rax, rbx

    test rax, rax
    jle .p_err                  ; BAWAL ZERO OR NEGATIVE

    xor edx, edx                ; oks na
    jmp .p_exit

.p_err:
    mov edx, 1                  ; mali input

.p_exit:
    add rsp, 32
    pop rdi
    pop rsi
    pop rbx
    ret

; -----------------------------------------------------
; [1] REGISTER APPLIANCE
; offset = index * 72 gamit lea + shl
; -----------------------------------------------------
register_appliance:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    sub rsp, 40

    lea rcx, [hdr_register]
    call printf

    ; CHECK KUNG PUNO NA (MAX 20)
    mov rax, [appliance_count]
    cmp rax, MAX_RECORDS
    jl .has_space
    lea rcx, [str_full_db]
    call printf
    jmp .reg_ret

.has_space:
    ; TANONG NGalan NG APPLIANCE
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
    ; copy sa temp_name (max 31)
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

    ; TANONG WATTAGE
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
    mov r12, rax                ; save wattage sa r12
    jmp .prompt_hours_loop

.err_watt_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_watt_loop

.err_watt_val:
    lea rcx, [err_watt_range]
    call printf
    jmp .prompt_watt_loop

    ; TANONG ILANG ORAS GAMIT PER DAY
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
    mov r13, rax                ; save hours sa r13
    jmp .store_record

.err_hour_nan:
    lea rcx, [err_invalid_num]
    call printf
    jmp .prompt_hours_loop

.err_hour_val:
    lea rcx, [err_hour_range]
    call printf
    jmp .prompt_hours_loop

    ; SAVE NA SA ARRAY
.store_record:
; offset = count * 72 (gamit *9 then *8)
    mov rax, [appliance_count]
    lea r14, [rax + rax * 8]
    shl r14, 3
    lea rdi, [appliance_table]
    add rdi, r14

    ; lagay ID
    mov rax, [next_id]
    mov [rdi + OFFSET_ID], rax
    inc qword [next_id]

    ; copy name (32 bytes)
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

    ; lagay wattage tsaka hours
    mov [rdi + OFFSET_WATT], r12
    mov [rdi + OFFSET_HOURS], r13

    ; zero out padding
    mov qword [rdi + OFFSET_PAD], 0
    mov qword [rdi + OFFSET_PAD + 8], 0

    inc qword [appliance_count]

    ; PRINT SUCCESS MESSAGE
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

; -----------------------------------------------------
; [2] VIEW ALL APPLIANCES
; -----------------------------------------------------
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

    xor ebx, ebx                ; loop index
.row_loop:
    cmp rbx, [appliance_count]
    jge .done_rows

; offset = index * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    lea rcx, [tbl_view_row]
    mov rdx, [rsi + OFFSET_ID]
    lea r8, [rsi + OFFSET_NAME]
    mov r9, [rsi + OFFSET_WATT]
    mov rax, [rsi + OFFSET_HOURS]
    mov [rsp + 32], rax         ; 5th arg nasa stack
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

; -----------------------------------------------------
; [3] UPDATE APPLIANCE BY ID
; -----------------------------------------------------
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

    ; HANAPIN MUNA YUNG ID SA TABLE
    mov r12, rax                ; hinahanap na ID
    call find_appliance_by_id   ; balik: RDI = pointer, 0 pag wala
    test rdi, rdi
    jz .upd_not_found

    mov r14, rdi                ; pointer ng record sa r14

    ; PAKITA MUNA CURRENT DETAILS
    lea rcx, [info_curr_vals]
    mov rdx, [r14 + OFFSET_ID]
    lea r8, [r14 + OFFSET_NAME]
    mov r9, [r14 + OFFSET_WATT]
    mov rax, [r14 + OFFSET_HOURS]
    mov [rsp + 32], rax
    call printf

    ; BAGONG PANGALAN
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
    ; palitan na yung name sa struct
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

    ; BAGONG WATTAGE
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

    ; BAGONG HOURS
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

; -----------------------------------------------------
; [4] DELETE APPLIANCE + USOG RECORDS
; -----------------------------------------------------
delete_appliance:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push rsi
    push rdi
    sub rsp, 40                 ; ALIGNED SA 16 BYTES BAGO MAG CALL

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

    mov r12, rax                ; hinahanap na ID
    call find_appliance_by_id   ; RDI = address ng record
    test rdi, rdi
    jz .del_not_found

    ; SAVE MUNA NAME BAGO BURAHIN
    lea rcx, [rdi + OFFSET_NAME]
    lea rdx, [temp_name]
    mov r13, rax                ; index ng idedelete

    ; copy sa temp_name
    mov ebx, NAME_LEN
.save_name_loop:
    mov al, [rcx]
    mov [rdx], al
    inc rcx
    inc rdx
    dec ebx
    jnz .save_name_loop

    ; USOG PABABA YUNG MGA KASUNOD NA RECORD
    mov rbx, r13                ; dest index
.shift_loop:
    mov rax, rbx
    inc rax                     ; src index
    cmp rax, [appliance_count]
    jge .done_shifting

; dest offset = rbx * 72
    lea rdi, [rbx + rbx * 8]
    shl rdi, 3
    lea rdx, [appliance_table]
    add rdi, rdx                ; dest address

; src offset = rax * 72
    lea rsi, [rax + rax * 8]
    shl rsi, 3
    add rsi, rdx                ; src address

    ; COPY 72 BYTES GAMIT REP MOVSB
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

; -----------------------------------------------------
; HANAPIN APPLIANCE BY ID (R12 = TARGET ID)
; balik sa RDI yung address, 0 pag di nahanap
; -----------------------------------------------------
find_appliance_by_id:
    xor eax, eax                ; simula sa 0
.search_loop:
    cmp rax, [appliance_count]
    jge .not_found

; offset = rax * 72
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

; -----------------------------------------------------
; [5] COMPUTE DAILY & MONTHLY KWH
; gamit fast_divmod10/100 dito
; daily = (W * H) / 10, monthly = daily * 30
; -----------------------------------------------------
calculate_consumption:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; STACK ALIGNMENT PARA DI MAGCRASH SA PRINTF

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

    xor ebx, ebx                ; loop index
    xor r14, r14                ; total daily kwh
    xor r15, r15                ; total monthly kwh

.cons_loop:
    cmp rbx, [appliance_count]
    jge .cons_done

; offset = index * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

; daily kwh = (W * H) / 10
    mov rax, [rsi + OFFSET_WATT]
    imul rax, [rsi + OFFSET_HOURS]
    call fast_divmod10
    mov r12, rax                ; daily kwh sa r12
    add r14, r12

; monthly kwh = daily * 30 (3*5*2)
    lea rax, [r12 + r12 * 2]    ; x3
    lea rax, [rax + rax * 4]    ; x15
    add rax, rax                ; x30 na
    mov r13, rax                ; monthly kwh sa r13
    add r15, r13

; SPLIT MONTHLY WHOLE AT DECIMAL
    mov rax, r13
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg monthly whole
    mov [rsp + 48], rdx         ; 7th arg monthly decimal

    lea rcx, [tbl_cons_row]     ; format string
    mov rdx, [rsi + OFFSET_ID]  ; ID ng appliance
    lea r8, [rsi + OFFSET_NAME] ; pangalan

; SPLIT DAILY WHOLE AT DECIMAL
    mov rax, r12
    call fast_divmod100
    mov r9, rax                 ; 4th arg daily whole
    mov [rsp + 32], rdx         ; 5th arg daily decimal
    call printf

    inc rbx
    jmp .cons_loop

.cons_done:
; SPLIT TOTAL MONTHLY
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; total monthly whole
    mov [rsp + 32], rdx         ; total monthly decimal

; SPLIT TOTAL DAILY
    mov rax, r14
    call fast_divmod100
    mov r12, rax                ; total daily whole
    mov r13, rdx                ; total daily decimal

    lea rcx, [tbl_cons_ftr]
    mov rdx, r12                ; total daily whole
    mov r8, r13                 ; total daily decimal
    mov r9, [rsp + 40]          ; total monthly whole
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

; -----------------------------------------------------
; [6] COMPUTE MONTHLY BILL (PHP)
; gamit fast_divmod10/100 dito
; cost = (monthly * rate) / 100
; -----------------------------------------------------
calculate_bill:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; STACK ALIGNMENT PARA DI MAGCRASH SA PRINTF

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

    mov r12, rax                ; rate nasa r12 (x100)
    jmp .render_bill

.err_rate:
    lea rcx, [err_rate_range]
    call printf
    jmp .prompt_rate_loop

.render_bill:
; PRINT HEADER + RATE
    mov rax, r12
    call fast_divmod100
    mov r8, rdx                 ; rate decimal
    mov rdx, rax                ; rate whole
    lea rcx, [tbl_bill_hdr]
    call printf

    xor ebx, ebx                ; loop index
    xor r14, r14                ; total bill sa r14

.bill_loop:
    cmp rbx, [appliance_count]
    jge .bill_done

; offset = index * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

; monthly kwh = daily * 30 (3*5*2)
    mov rax, [rsi + OFFSET_WATT]
    imul rax, [rsi + OFFSET_HOURS]
    call fast_divmod10
    lea rax, [rax + rax * 2]    ; x3
    lea rax, [rax + rax * 4]    ; x15
    mov r13, rax                ; monthly kwh sa r13

; cost = (monthly * rate) / 100
    mov rax, r13
    imul rax, r12
    call fast_divmod100
    mov r15, rax                ; cost ng appliance na to
    add r14, r15

; SPLIT COST WHOLE AT DECIMAL
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; cost whole
    mov [rsp + 48], rdx         ; cost decimal

; SPLIT MONTHLY KWH
    mov rax, r13
    call fast_divmod100
    mov r9, rax                 ; monthly kwh whole
    mov [rsp + 32], rdx         ; monthly kwh decimal

    lea rcx, [tbl_bill_row]
    mov rdx, [rsi + OFFSET_ID]
    lea r8, [rsi + OFFSET_NAME]
    call printf

    inc rbx
    jmp .bill_loop

.bill_done:
; SPLIT GRAND TOTAL BILL
    mov rax, r14
    call fast_divmod100
    mov r8, rdx                 ; total bill decimal
    mov rdx, rax                ; total bill whole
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

; -----------------------------------------------------
; [7] ENERGY RANKING (HIGHEST TO LOWEST DAPAT)
; selection sort gamit cmov para walang branch jump
; -----------------------------------------------------
energy_ranking:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; STACK ALIGNMENT PARA DI MAGCRASH SA PRINTF

    lea rcx, [hdr_ranking]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .rank_ret

.has_records:
; LAGAY MUNA LAHAT SA RANK ARRAYS
    xor ebx, ebx
    xor r14, r14                ; grand total kwh
    lea r10, [rank_indices]
    lea r11, [rank_kwh]

.pop_loop:
    cmp rbx, [appliance_count]
    jge .done_pop

; offset = index * 72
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
; SELECTION SORT NA
    xor ebx, ebx                ; outer loop i
    lea r10, [rank_indices]
    lea r11, [rank_kwh]

.sort_outer:
    mov rax, [appliance_count]
    dec rax
    cmp rbx, rax
    jge .sort_done

    mov r12, rbx                ; max index muna si i
    mov r13, rbx
    inc r13                     ; inner loop j = i + 1

.sort_inner:
    cmp r13, [appliance_count]
    jge .swap_check

; CHECK KUNG MAS MALAKI TO KAYSA SA CURRENT MAX
    mov rax, [r11 + r13 * 8]
    cmp rax, [r11 + r12 * 8]
    cmovl r12, r13              ; UPDATE MAX INDEX

    inc r13
    jmp .sort_inner

.swap_check:
    cmp r12, rbx
    je .next_outer

    ; SWAP YUNG KWH VALUES
    mov rax, [r11 + rbx * 8]
    mov rdx, [r11 + r12 * 8]
    mov [r11 + rbx * 8], rdx
    mov [r11 + r12 * 8], rax

    ; SWAP DIN YUNG MGA INDEX
    mov rax, [r10 + rbx * 8]
    mov rdx, [r10 + r12 * 8]
    mov [r10 + rbx * 8], rdx
    mov [r10 + r12 * 8], rax

.next_outer:
    inc rbx
    jmp .sort_outer

.sort_done:
    ; PRINT NA YUNG RANKING TABLE
    lea rcx, [tbl_rank_hdr]
    call printf

    xor ebx, ebx                ; pang ilang rank

.print_rank_loop:
    cmp rbx, [appliance_count]
    jge .print_rank_done

    lea r10, [rank_indices]
    lea r11, [rank_kwh]
    mov r12, [r10 + rbx * 8]     ; tunay na index sa table
    mov r13, [r11 + rbx * 8]     ; monthly kWh hundredths

; offset = r12 * 72
    lea rax, [r12 + r12 * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

; COMPUTE PERCENT SHARE
    xor r15, r15
    test r14, r14
    jz .pct_zero
    mov rax, r13
    imul rax, 10000
    xor edx, edx
    div r14
    mov r15, rax                ; percentage x100
.pct_zero:

; SPLIT PERCENTAGE
    mov rax, r15
    call fast_divmod100
    mov [rsp + 48], rax         ; percent whole
    mov [rsp + 56], rdx         ; percent decimal

; SPLIT MONTHLY KWH
    mov rax, r13
    call fast_divmod100
    mov [rsp + 32], rax         ; monthly kwh whole
    mov [rsp + 40], rdx         ; monthly kwh decimal

    lea rcx, [tbl_rank_row]
    lea rdx, [rbx + 1]          ; rank + 1 (1-based)
    mov r8, [rsi + OFFSET_ID]   ; 3rd arg: ID
    lea r9, [rsi + OFFSET_NAME] ; 4th arg: Name
    call printf

    inc rbx
    jmp .print_rank_loop

.print_rank_done:
    lea rcx, [tbl_rank_ftr]
    call printf

    ; PRINT YUNG TOP 1 SA BABA
    lea r10, [rank_indices]
    lea r11, [rank_kwh]
    mov r12, [r10]              ; index ng rank 1
; offset = r12 * 72
    lea rax, [r12 + r12 * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax
    mov r13, [r11]              ; kwh ng rank 1

    ; PERCENTAGE NG RANK 1
    xor r15, r15
    test r14, r14
    jz .top_pct_zero
    mov rax, r13
    imul rax, 10000
    xor edx, edx
    div r14
    mov r15, rax
.top_pct_zero:

; SPLIT TOP 1 PERCENTAGE
    mov rax, r15
    call fast_divmod100
    mov [rsp + 40], rax         ; pct whole
    mov [rsp + 48], rdx         ; pct decimal

; SPLIT TOP 1 MONTHLY KWH
    mov rax, r13
    call fast_divmod100
    mov r9, rax                 ; monthly whole
    mov [rsp + 32], rdx         ; monthly decimal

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

; -----------------------------------------------------
; [8] ENERGY SAVING TIPS / RECOMMENDATIONS
; gamit fast_divmod10/100 dito
; -----------------------------------------------------
energy_recommendations:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; STACK ALIGNMENT PARA DI MAGCRASH SA PRINTF

    lea rcx, [hdr_recommend]
    call printf

    mov rax, [appliance_count]
    test rax, rax
    jnz .has_records
    lea rcx, [str_empty_db]
    call printf
    jmp .rec_ret

.has_records:
    xor ebx, ebx                ; loop index

.rec_loop:
    cmp rbx, [appliance_count]
    jge .rec_general

; offset = index * 72
    lea rax, [rbx + rbx * 8]
    shl rax, 3
    lea rsi, [appliance_table]
    add rsi, rax

    mov r12, [rsi + OFFSET_WATT]
    mov r13, [rsi + OFFSET_HOURS]

    ; CPU HACK: Monthly kWh = ((W * H) / 10) * 30
    mov rax, r12
    imul rax, r13
    call fast_divmod10
    lea rax, [rax + rax * 2]
    lea rax, [rax + rax * 4]
    add rax, rax
    mov r14, rax                ; monthly kwh sa r14

; PRINT HEADER NG DEVICE
    mov rax, r14
    call fast_divmod100
    mov [rsp + 40], rax         ; 6th arg monthly whole
    mov [rsp + 48], rdx         ; 7th arg monthly decimal
    mov [rsp + 32], r13         ; hours per day

    lea rcx, [rec_app_hdr]
    mov rdx, [rsi + OFFSET_ID]  ; ID ng appliance
    lea r8, [rsi + OFFSET_NAME] ; pangalan
    mov r9, r12                 ; wattage
    call printf

    ; CHECK KUNG MATAAS WATTAGE (>1000W)
    cmp r12, 1000
    jbe .chk_hours
    lea rcx, [rec_high_watt]
    call printf

.chk_hours:
    ; CHECK KUNG MATAGAL NAKABUKAS (>12 HRS)
    cmp r13, 12
    jbe .chk_monthly
    lea rcx, [rec_long_hours]
    call printf

.chk_monthly:
    ; CHECK MONTHLY KWH TIERS
    ; HIGH (> 100 kWh)
    ; MODERATE (50 - 100 kWh)
    ; LOW (< 50 kWh)
    cmp r14, 10000
    jbe .chk_mod
    lea rcx, [rec_high_cons]
    call printf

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

BITS 64
GLOBAL _start
DEFAULT ABS

; Part 2 is nearly identical to part 1. The only change is that the branches in `_start.max_loop` use jl/cmovl instead of jg/cmovg
; and that we default initialize counts with 0xFFFFFFFF instead of 0

read_refill:
    xor eax, eax ; read
    mov rdi, QWORD [input_fd]
    mov rsi, read_buffer
    mov rdx, 4096
    syscall
    ; we need to fill the slot one after the end of what was read with 0xFF.
    ; if this returns 0 we're at the end so we return 0
    test rax, rax
    jz read_number.end_of_input
    add rax, read_buffer
    mov [rax], DWORD 0xFFFFFFFF
    mov r15, read_buffer
    ; implicit fallthrough to read_number
; r15 = read pointer
read_number:
    mov eax, [r15]
    cmp eax, 0xFFFFFFFF ; check for the end of the read buffer
    je read_refill
    mov ebx, eax
    and ebx, 0x000000FF ; if the first byte is '\n', we know we're at the end of the input so we return 0
    cmp ebx, 10
    je .end_of_input

    add r15, 4
    ; x86 is little endian so we need to do this in reverse:
    ; let's call a = eax[24..31], b = eax[16..23], c = eax[8..15]
    ; we want to compute the actual number as 100 * a + 10 * b + c

    sub eax, 0x00303030 ; turn all the digit characters into numbers

    mov ecx, eax
    and ecx, 0x00FF0000 ; ecx = c << 16
    sar ecx, 16         ; ecx = c

    mov ebx, eax
    and ebx, 0x0000FF00     ; ebx = b << 8
    sar ebx, 7              ; ebx = 2*b
    lea ebx, [ebx+4*ebx]    ; ebx = 10*b 

    and eax, 0x000000FF ; eax = a
    shl eax, 2 ; eax = 4*a
    mov edx, eax
    shl edx, 3 ; edx = 32*a
    lea edx, [edx, 2*edx] ; edx = 96*a
    add eax, edx ; edx = 100*a
    add eax, ebx
    add eax, ecx
    ret

.end_of_input:
    xor eax, eax
    ret

print_number:
    mov rbp, rsp
    test rax, rax
    jz .exactly_zero
    
    dec rsp
    mov [rsp], BYTE 0x0A ; trailing '\n'. we push the numbers on the stack in reverse order so we need to push this first

    mov rcx, 10 ; we need a register to store the divisor
.to_string_loop:
    xor edx, edx ; we need to zero rdx since div uses that
    div rcx
    add dl, 48 ; dl = '0' + (rax `rem` 10)
    ; push does not support individual bytes
    ; so we have to push our byte manually
    dec rsp
    mov [rsp], dl

    test rax, rax
    jnz .to_string_loop

    jmp .print_from_stack
.exactly_zero:
    push WORD 0x0A30 ; "0\n" (little endian)
    ; implicit fallthrough
.print_from_stack:
    mov rax, 1 ; write
    mov rdi, 1 ; stdout
    mov rsi, rsp
    mov rdx, rbp
    sub rdx, rsp ; size (rsp < rbp)
    syscall
    mov rsp, rbp
    ret



_start:
    mov r15, read_buffer_end
    mov rax, 2 ; open
    mov rdi, input_filename
    xor esi, esi
    xor edx, edx
    syscall
    mov [input_fd], rax
    
.count_loop:
    call read_number
    test rax, rax
    jz .count_done
    inc DWORD [count_buffer+4*rax]
    jmp .count_loop
.count_done:
    ; rbx, rcx, rdx = count_buffer + value with maximum 1/2/3 cont
    ; (we don't need to initialize these since we're immediately going to override then)
    mov r11, 0xFFFFF ; maximum count (1/2/3)
    mov r12, 0xFFFFF
    mov r13, 0xFFFFF

    mov rdi, count_buffer
    lea rsi, [rdi+4096] ; rsi = end of buffer    

    ; we can skip a jump if we start with the end of the loop here
    sub rdi, 4
.max_loop:
    add rdi, 4
    cmp rdi, rsi
    jge .max_done

    mov eax, [rdi]

    cmp rax, r11
    jl .largest

    cmp rax, r12
    jl .second_largest

    cmp rax, r13
    cmovl rdx, rdi
    cmovl r13, rax
    jmp .max_loop

.largest:
    mov rdx, rcx
    mov r13, r12

    mov r12, r11
    mov rcx, rbx

    mov rbx, rdi  ; if (count_buffer[i] > max[0]): rbx = count_buffer + i
    mov r11, rax  ; if (count_buffer[i] > max[0]): r11 = count_buffer[i]
    jmp .max_loop
.second_largest:
    mov rdx, rcx ; shift one over
    mov r13, r12

    mov rcx, rdi
    mov r12, rax
    jmp .max_loop
.max_done:
    sub rbx, count_buffer
    sub rcx, count_buffer
    sub rdx, count_buffer
    sar rbx, 2
    sar rcx, 2
    sar rdx, 2
    mov rax, rbx
    imul rax, rcx
    imul rax, rdx

    call print_number

    mov rax, 60 ; exit
    xor edi, edi
    syscall


section .data
    ; we only have 3-digit numbers so 4 KB is enough to store the count for all of them as a 32 bit number.
    ; every count is implicitly 0 initially
    count_buffer: times 4096 db -1
    
    read_buffer: times 4096 db 0
    ; we include a single 0xFF as a sentinel value after the actual buffer.
    ; this means that when we hit the end of the buffer, we will read 0xFFFFFFFF
    ; and know that we need to read again.
    ;
    ; this value here is needed in case the buffer is entirely filled.
    ; that might not always be the case so the read loop *also* manually
    ; adds 4 0xFF bytes after the amount read anyway
    read_buffer_end: times 4 db 0xFF
    input_fd: dq 0
    input_filename: db "../input.txt", 0

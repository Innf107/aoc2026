BITS 64
GLOBAL _start
DEFAULT ABS

read_refill:
    xor eax, eax ; read
    mov rdi, QWORD [input_fd]
    mov rsi, read_buffer
    mov rdx, 4096
    syscall
    ; if this returns 0 we're at the end so we return 0
    test rax, rax
    jz count_numbers.end_of_input
    add rax, read_buffer
    mov r14, rax
    mov r15, read_buffer
    ; implicit fallthrough to count_numbers
; r14 = end of read buffer
; r15 = read pointer
count_numbers:
    vmovdqa ymm0, [r15]
    add r15, 32
    cmp r15, r14
    jg .non_vectorized_count

    vpsubd ymm0, ymm15 ; convert all digit characters into numbers
    
    vandps ymm1, ymm0, ymm14 ; mask out the last byte
    vpmulld ymm1, ymm1, ymm11 ; *= 100

    vandps ymm2, ymm0, ymm13 ; mask out the central byte
    vpsrld ymm2, ymm2, 8
    vpmulld ymm2, ymm2, ymm10 ; *= 10

    vandps ymm3, ymm0, ymm12
    vpsrld ymm3, ymm3, 16

    vpaddd ymm1, ymm1, ymm2
    vpaddd ymm1, ymm1, ymm3

    vpaddd ymm1, ymm1, ymm9

    vextractps eax, xmm1, 0
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 1
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 2
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 3
    inc [count_buffer+4*eax]

    vextracti128 xmm1, ymm1, 1
    vextractps eax, xmm1, 0
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 1
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 2
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 3
    inc [count_buffer+4*eax]
    vextractps eax, xmm1, 4
    inc [count_buffer+4*eax]
    jmp count_numbers
.non_vectorized_count:
    sub r15, 32
.non_vectorized_loop:
    cmp r15, r14
    jge read_refill
    mov eax, [r15]
    sub eax, 0x00303030
    add r15, 4
    mov ebx, eax
    and ebx, 0x000000FF
    imul ebx, 100

    mov ecx, eax
    and ecx, 0x0000FF00
    sar ecx, 8
    imul ecx, 10
    add ebx, ecx

    and eax, 0x00FF0000
    sar eax, 16
    add eax, ebx
    inc DWORD [count_buffer+4*eax]

    jmp .non_vectorized_loop

.end_of_input:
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

    vpbroadcastd ymm15, [subtract_mask]
    vpbroadcastd ymm14, [a_mask]
    vpbroadcastd ymm13, [b_mask]
    vpbroadcastd ymm12, [c_mask]
    vpbroadcastd ymm11, [one_hundred]
    vpbroadcastd ymm10, [ten]


    call read_refill

    ; rbx, rcx, rdx = count_buffer + value with maximum 1/2/3 cont
    ; (we don't need to initialize these since we're immediately going to override then)
    xor r11, r11 ; maximum count (1/2/3)
    xor r12, r12
    xor r13, r13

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
    jg .largest

    cmp rax, r12
    jg .second_largest

    cmp rax, r13
    cmovg rdx, rdi
    cmovg r13, rax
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
    count_buffer: times 4096 db 0

    align 32
    read_buffer: times 4096 db 0
    ; we include a single 0xFF as a sentinel value after the actual buffer.
    ; this means that when we hit the end of the buffer, we will read 0xFFFFFFFF
    ; and know that we need to read again.
    ;
    ; this value here is needed in case the buffer is entirely filled.
    ; that might not always be the case so the read loop *also* manually
    ; adds 4 0xFF bytes after the amount read anyway
    read_buffer_end: times 32 db 0xFF
    input_fd: dq 0
section .rodata
    input_filename: db "../input.txt", 0
    subtract_mask: dd 0x00303030
    c_mask: dd 0x00FF0000
    b_mask: dd 0x0000FF00
    a_mask: dd 0x000000FF
    one_hundred: dd 100
    ten: dd 10
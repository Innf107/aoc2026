BITS 64
GLOBAL _start
DEFAULT ABS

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


; r14 = end of current_line (one past the last byte)
; r15 = read index
read_line:
    mov r14, current_line
.loop:
    xor rax, rax
    mov al, [r15]
    cmp al, 0xFF
    je .read_refill
    inc r15
    cmp al, 0x0A ; '\n'
    je .loop ; we just skip newlines
    mov [r14], al
    inc r14
    jmp .loop

.read_refill:
    xor eax, eax ; read
    mov rdi, QWORD [input_fd]
    mov rsi, read_buffer
    mov rdx, 4096
    syscall
    ; we need to fill the slot one after the end of what was read with 0xFF.
    ; if this returns 0 we're at the end so we return 0
    test rax, rax
    jz .end_of_input
    mov [rax+read_buffer], DWORD 0xFFFFFFFF
    mov r15, read_buffer
    jmp .loop
.end_of_input:
    mov [r14], 0x0A ; we still insert a trailing newline as a sentinel
    ret

reset_line:
    mov r8, 0

.loop:
    vmovdqa ymm0, [current_line+r8]
    vmovdqa [active_line+r8], ymm0
    add r8, 32
    ; it's okay if we overshoot r13 here sicne that only means we'll copy back a few more unchanged bytes
    cmp r8, r13
    jb .loop
    ret


; r13 = current attempted size
try_line:
    ; clear the higher bits since we're only going to use them as byte registers
    xor ecx, ecx
    xor edx, edx
.try_next_size:
    inc r13
    call reset_line

    lea rax, [current_line+r13] ; rax = next byte in the input to look at
    xor ebx, ebx ; rbx = next byte in the reference to look at (cyclically)
.attempt:
    mov cl, [rax]
    cmp cl, 0x0A
    je .done
    cmp cl, 0x3F
    je .success

    mov dl, [active_line+rbx]
    cmp dl, 0x3F ; '?': wildcard
    cmove edx, ecx
    mov [active_line+rbx], dl

    cmp dl, cl
    jne .try_next_size
    ; the bytes are matching so far
.success:
    inc rax
    inc rbx

    xor edi, edi
    cmp rbx, r13
    cmovge rbx, rdi ; reset on overflow
    jmp .attempt
.done:
    add r12, r13
    ret

_start:
    mov r15, read_buffer_end
    mov rax, 2 ; open
    mov rdi, input_filename
    xor esi, esi
    xor edx, edx
    syscall
    mov [input_fd], rax
    
.loop:
    call read_line
    cmp r14, current_line
    je .done

    mov r13, 0 ; we set this to 0 since try_line immediately increments it
    call try_line
    jmp .loop

.done:
    mov rax, r12
    call print_number

    mov rax, 60 ; exit
    xor edi, edi
    syscall


section .data    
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

    ; the line is really massive this time
    align 64
    current_line: times 32768 db 0
    align 64
    active_line: times 32768 db 0
    ; some padding just so its okay if we overrun this slightly
    times 64 db 0
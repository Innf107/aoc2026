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


; r15 = read index
read_refill:
    xor eax, eax ; read
    mov rdi, QWORD [input_fd]
    mov rsi, read_buffer
    mov rdx, 4096
    syscall
    ; we need to fill the slot one after the end of what was read with 0xFF.
    ; if this returns 0 we're at the end so we return 0
    test rax, rax
    jz _start.end_of_input
    mov [rax+read_buffer], DWORD 0xFFFFFFFF
    mov r15, read_buffer
    jmp _start.loop

_start:
    mov r15, read_buffer_end
    mov rax, 2 ; open
    mov rdi, input_filename
    xor esi, esi
    xor edx, edx
    syscall
    mov [input_fd], rax
    
    ; distance
    mov r14, 0
    mov r13, 0 ; last waypoint

    jmp read_refill
.loop:
    mov BYTE al, [r15]
    cmp al, 0xFF
    je read_refill

    and eax, 0b11111  ; we only care about the last 5 bytes
    inc r15
    
    mov al, [rax+translation_buffer] ; al = actual waypoint index
    mov rdx, rax

    mov rbx, 6 
    sub rdx, r13
    lea rcx, [rdx+6] ; lea does not set any flags so this is okay

    cmove rdx, rbx ; if we move from a waypoint to itself, we need to take the full 6 steps (instead of 0)
    cmovl rdx, rcx ; if we move "backwards" we need to add 6 (to compute the `mod` 6)

    add r14, rdx

    mov r13, rax
    jmp .loop

.end_of_input:
    mov rax, r14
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

section .rodata
    ; align the translation buffer to a cache line
    align 64
    translation_buffer:
        times 2 db 0
        db 4 ; b (2) -> 4 
        times 4 db 0
        db 3 ; g (7) -> 3
        times 7 db 0
        db 1 ; o (15) -> 1
        times 2 db 0
        db 0 ; r(18) -> 0
        times 3 db 0
        db 5 ; v (22) -> 5
        db 4 ; b (23) -> 4
        times 1 db 0
        db 2 ; y (25) -> 2
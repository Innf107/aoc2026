layout asm
layout regs
focus cmd
break _start.max_loop
display ($rdi - (long long)&count_buffer)/4
display *((int*)$rdi)
display ($rbx - (long long)&count_buffer)/4
display $ecx
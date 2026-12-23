; loads/stores and loops: fibonacci into 0x0500, copy + sum into 0x0600
        li   r6, 0x0500
        addi r1, r0, 0
        addi r2, r0, 1
        addi r5, r0, 20        ; 20 terms
fib:    sw   r1, 0(r6)
        add  r3, r1, r2
        mov  r1, r2
        mov  r2, r3
        addi r6, r6, 1
        addi r5, r5, -1
        bne  r5, r0, fib
        li   r6, 0x0500
        li   r7, 0x0600
        addi r5, r0, 20
        addi r4, r0, 0
copy:   lw   r1, 0(r6)
        sw   r1, 31(r7)        ; copy to 0x061F..
        add  r4, r4, r1
        addi r6, r6, 1
        addi r7, r7, 1
        addi r5, r5, -1
        bne  r5, r0, copy
        li   r6, 0x0600
        sw   r4, 0(r6)         ; sum
        lw   r2, -1(r6)        ; load from 0x05FF (never written = 0)
        sw   r2, 1(r6)
        halt

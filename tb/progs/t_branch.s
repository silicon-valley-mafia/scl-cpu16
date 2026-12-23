; branches, jumps, JAL/JR subroutine (shift-add multiply), GPIO
        li   r6, 0x0700
        addi r1, r0, 3
        addi r2, r0, 3
        beq  r1, r2, ok1
        sw   r1, 0(r6)         ; must be skipped
ok1:    bne  r1, r2, bad
        addi r3, r0, 1
        sw   r3, 1(r6)
        jmp  over
bad:    sw   r6, 2(r6)         ; must never run
over:   li   r1, 1234
        li   r2, 51
        jal  mul               ; r3 = r1 * r2
        sw   r3, 3(r6)
        li   r1, 0xFFFF
        li   r2, 7
        jal  mul
        sw   r3, 4(r6)
        ; GPIO: gpo=1, gio released -> IN = {gio=1, gpi1=0, gpi0=1}
        addi r1, r0, 3
        out  r1
        in   r3
        sw   r3, 5(r6)
        ; gio pulled low (bit1 = 0), gpo = 1 -> IN = 0b001
        addi r1, r0, 1
        out  r1
        in   r3
        sw   r3, 6(r6)
        ; final state: gpo = 0, gio released
        addi r1, r0, 2
        out  r1
        halt
; mul: r3 = r1 * r2 (16-bit), uses r4, r5; returns via r7
mul:    addi r3, r0, 0
        addi r5, r0, 1
mloop:  beq  r2, r0, mdone
        and  r4, r2, r5
        beq  r4, r0, mskip
        add  r3, r3, r1
mskip:  shl  r1, r1, r5
        shr  r2, r2, r5
        jmp  mloop
mdone:  jr   r7

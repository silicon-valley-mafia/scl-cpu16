; ALU, shifts, immediates, r0 = 0. Results stored from word 0x0400.
        li   r1, 0x1234
        li   r2, 0xF00F
        li   r6, 0x0400
        add  r3, r1, r2
        sw   r3, 0(r6)
        sub  r3, r1, r2
        sw   r3, 1(r6)
        and  r3, r1, r2
        sw   r3, 2(r6)
        or   r3, r1, r2
        sw   r3, 3(r6)
        xor  r3, r1, r2
        sw   r3, 4(r6)
        slt  r3, r2, r1        ; signed: -4081 < 4660 -> 1
        sw   r3, 5(r6)
        sltu r3, r2, r1        ; unsigned: 0xF00F < 0x1234 -> 0
        sw   r3, 6(r6)
        mov  r3, r2
        sw   r3, 7(r6)
        addi r4, r0, 5
        shl  r3, r1, r4
        sw   r3, 8(r6)
        shr  r3, r2, r4
        sw   r3, 9(r6)
        sra  r3, r2, r4
        sw   r3, 10(r6)
        addi r4, r0, 15
        sra  r3, r2, r4
        sw   r3, 11(r6)
        shl  r3, r2, r0        ; shift by 0
        sw   r3, 12(r6)
        shl  r1, r1, r1        ; rd = rs = rt (0x1234 & 15 = 4)
        sw   r1, 13(r6)
        addi r3, r1, -32
        sw   r3, 14(r6)
        add  r0, r1, r2        ; write to r0 is ignored
        sw   r0, 15(r6)
        lui  r5, 511
        oril r5, 127
        sw   r5, 16(r6)
        addi r5, r5, 1         ; wrap to 0
        sw   r5, 17(r6)
        halt

; pipeline hazards: back-to-back RAW (EX/MEM and MEM/WB forwarding), load-use stalls,
; branch on a loaded value, store of a fresh result, JAL/JR, flush after a taken branch,
; and an instruction placed after HALT that must never execute.
        li   r6, 0x0800
        addi r1, r0, 5
        addi r2, r1, 3        ; forward from EX/MEM -> 8
        add  r3, r2, r1       ; forward from EX/MEM and MEM/WB -> 13
        sub  r4, r3, r2       ; -> 5
        sw   r4, 0(r6)        ; store data forwarded
        sw   r3, 1(r6)
        lw   r5, 1(r6)        ; load ...
        addi r5, r5, 1        ; ... use (1 stall) -> 14
        sw   r5, 2(r6)
        lw   r1, 0(r6)        ; 5
        beq  r1, r4, lb1      ; branch on a just-loaded value (taken)
        sw   r6, 3(r6)        ; flushed
lb1:    lw   r2, 2(r6)        ; 14
        sw   r2, 4(r6)        ; load-use into store data
        lw   r3, 4(r6)
        add  r4, r3, r3       ; load-use on both operands -> 28
        sw   r4, 5(r6)
        jal  sub1
        sw   r7, 6(r6)        ; return address
        sw   r1, 7(r6)        ; 42 from the subroutine
        lui  r2, 1
        oril r2, 5            ; 0x0085
        sw   r2, 8(r6)
        addi r1, r0, -1
        addi r2, r0, 4
        sra  r3, r1, r2       ; 0xFFFF
        shr  r4, r1, r2       ; 0x0FFF
        shl  r5, r1, r2       ; 0xFFF0
        sw   r3, 9(r6)
        sw   r4, 10(r6)
        sw   r5, 11(r6)
        addi r1, r0, 0
        beq  r1, r0, end      ; taken right after its producer
        addi r1, r0, 9        ; flushed
        addi r1, r0, 9        ; flushed
end:    sw   r1, 12(r6)
        halt
        sw   r6, 13(r6)       ; after HALT: must never execute
sub1:   li   r1, 42
        jr   r7

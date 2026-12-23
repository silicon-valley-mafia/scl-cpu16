# CPU16 — specification v1.0 (as implemented in rtl/cpu16_core.v; ISA unchanged from v0.2)

A 16-bit multi-cycle CPU for the SCL 0.8 µm CP8D process. Program and data live in an external
SPI SRAM (23LC1024-class, mode 0); the die holds only the core. Clock target 10 MHz.

## Programmer's model
- 8 registers r0..r7, 16 bit; r0 reads 0; r7 = link register for JAL. Register file is not reset.
- PC = 16-bit **word** address (64 K words = 128 KB). Reset PC = 0.
- Instruction: `op[15:12] rd[11:9] rs[8:6] rt[5:3] fn[2:0]`; imm6 = [5:0] signed, imm9 = [8:0], imm12 = [11:0] signed.

| op | mnemonic | action |
|---|---|---|
| 0 | ADD SUB AND OR XOR SLT SLTU MOV (fn 0..7) | rd = rs op rt (SLT signed, MOV rd = rs) |
| 1 | ADDI rd, rs, imm6 | rd = rs + sext(imm6) |
| 2 | LW rd, imm6(rs) | rd = mem[rs + sext(imm6)] |
| 3 | SW rd, imm6(rs) | mem[rs + sext(imm6)] = rd |
| 4 / 5 | BEQ / BNE rd, rs, imm6 | if (rd ==/!= rs) pc = pc+1+sext(imm6) |
| 6 | LUI rd, imm9 | rd = imm9 << 7 |
| 7 | JMP imm12 | pc = pc+1+sext(imm12) |
| 8 | JAL imm12 | r7 = pc+1; pc = pc+1+sext(imm12) |
| 9 | JR rs | pc = rs |
| A | IN rd | rd = {13'b0, gio, gpi1, gpi0} (synchronised) |
| B | OUT rs | gpo = rs[0]; gio_oen = rs[1] |
| C | SHL / SHR / SRA rd, rs, rt (fn[1:0] 0/1/2-3) | rd = rs shifted by rt[3:0]; 1 bit per cycle |
| D | ORIL rd, imm9 | rd = rd \| imm9 |
| E | NOP | — |
| F | HALT | stop; `halted` = 1 until reset |

Pseudo-ops: `li rd, k` = LUI + ORIL; `nop` = 0xE000.

## Microarchitecture
Classic 5-stage pipeline: **IF → ID → EX → MEM → WB** (v0.2 multi-cycle core archived in `rtl/archive/cpu16_mc_core.v`).

| stage | work |
|---|---|
| IF | SPI READ of the word at PC into a fetch buffer |
| ID | decode; register-file read with write-through bypass from WB; load-use hazard check |
| EX | forwarding muxes; ALU, barrel shifter, LUI/ORIL/IN; branch/jump resolution; OUT updates gpo/gio |
| MEM | SPI READ (LW) / WRITE (SW) |
| WB | register-file write |

Hazards:
- **Data**: forwarding EX/MEM → EX and MEM/WB → EX; WB → ID bypass for the register-file read.
- **Load-use**: if the instruction in ID reads the register an LW in EX is loading, one bubble is inserted into EX (IF/ID and PC hold); the value is then forwarded from MEM/WB.
- **Control**: branches and jumps resolve in EX; a taken branch squashes IF/ID and the fetched word (2-instruction penalty, no prediction).
- **Structural**: IF and MEM share the single SPI port. The whole pipeline freezes while an access is outstanding; MEM has priority (older instruction).
- **HALT**: when HALT moves from ID to EX, fetching stops and younger instructions are squashed; `halted` rises when HALT reaches WB, so all older instructions complete.

SPI master: mode 0, SCK = clk/2, 48-bit frame = cmd (03 READ / 02 WRITE) + 24-bit byte address `{7'b0, wordaddr, 1'b0}` + 16 data bits (big-endian).
MISO sampled on the clock edge that raises SCK; CS_N rises one clock after the last SCK fall; ≈ 98 clocks per access. The frame is bit-selected
straight from the (frozen) pipeline registers; only a 16-bit receive register is kept.

Performance note: every instruction needs one SPI fetch, so throughput stays ≈ 100 kIPS at 10 MHz — the pipeline is here for its hazard
logic (the learning goal), not for speed. A prefetch/burst fetch path is the natural v1.1 if speed matters.

Reset: rst_n and boot_hold combined (`rst_n & ~boot_hold`), 2-FF synchronised, synchronous reset. gpi0 / gpi1 / gio 2-FF synchronised.

Synthesis (syn3): 2594 cells, 364 flip-flops. Needs the 4 mm pad frame (the 3 mm core cannot place/route it, TUNING_LOG #7, #8, #14).

## Pins (12 signal pads; reuses the proven I2C-PWM pad slots)
| pad | cell | signal |
|---|---|---|
| 1 | IPSH00 | clk |
| 2 | IPSH00 | rst_n |
| 3 | IPSH00 | spi_miso |
| 4 | BPT101 | gio (open-drain: core drives `gio_oen`, reads `gio_in`) |
| 5 | IPSH00 | boot_hold |
| 6 | IPSH00 | gpi0 |
| 19 | OTPD02 | spi_sck |
| 18 | OTPD02 | spi_cs_n |
| 17 | OTPD02 | spi_mosi |
| 16 | OTPD02 | halted |
| 15 | OTPD02 | gpo |
| 14 | IPSH00 | gpi1 |

## Board bring-up
1. Hold BOOT_HOLD = 1: CPU in reset, CS_N = 1, SCK = 0, MOSI = 0.
2. Host (MCU) loads the program into the SRAM. The CPU's SPI outputs are push-pull, so the board must isolate them while the host drives the bus: 74HC125 enabled by ~BOOT_HOLD, or 1 kΩ series resistors on the CPU outputs.
3. Release BOOT_HOLD; wait for HALTED = 1.
4. Re-assert BOOT_HOLD and read results back from the SRAM.

## Verification
`tools/cpu16.py` = assembler + instruction-set simulator + random program generator. `tb/tb_cpu16.v` runs 7 programs incl. `t_hazard`
(`tb/progs/*.hex`) against an SPI SRAM model and checks every `.exp` line (ISS golden memory + final GPIO).
Same bench is reused for gate-level simulation (zero-delay + SDF min/typ/max).

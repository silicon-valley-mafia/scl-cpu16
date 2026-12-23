# CPU16 — specification v0.2 (as implemented in rtl/cpu16_core.v)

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
FSM FETCH → FWAIT → EXEC → (MEM | SHIFT) → FETCH; HALT is terminal. One SPI transaction per fetch / load / store.

SPI master: mode 0, SCK = clk/2, 48-bit frame = cmd (03 READ / 02 WRITE) + 24-bit byte address `{7'b0, wordaddr, 1'b0}` + 16 data bits (big-endian).
MISO sampled on the clock edge that raises SCK; CS_N rises one clock after the last SCK fall. ≈ 98 clocks per access → ≈ 100 kIPS at 10 MHz.

Reset: rst_n and boot_hold combined (`rst_n & ~boot_hold`), 2-FF synchronised, synchronous reset. gpi0 / gpi1 / gio 2-FF synchronised.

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
`tools/cpu16.py` = assembler + instruction-set simulator + random program generator. `tb/tb_cpu16.v` runs 6 programs
(`tb/progs/*.hex`) against an SPI SRAM model and checks every `.exp` line (ISS golden memory + final GPIO).
Same bench is reused for gate-level simulation (zero-delay + SDF min/typ/max).

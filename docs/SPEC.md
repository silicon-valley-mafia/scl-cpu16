# CPU16 — specification v0.1 (draft)

Goal: the smallest useful 16-bit CPU that fits the SCL CP8D 3 mm die (2 metal layers, ~2.5k logic cells budget,
≤ 24 signal pads) and can be brought up on the bench with an Arduino or USB-SPI adapter and a scope.

## Key decisions (and why)
| Decision | Choice | Why |
|---|---|---|
| Word / address | 16-bit data, 16-bit word address (128 KB) | real 16-bit machine, fits a 23LC1024 SPI SRAM |
| Memory | external SPI SRAM, von Neumann (code + data) | no SRAM macro in CP8D; on-chip RAM from flops would not fit |
| Registers | 8 × 16, R0 hard-wired 0 | 112 flops; fallback 4 regs if area fails (record in TUNING_LOG) |
| Pipeline | none: multi-cycle FSM (fetch over SPI, decode, execute, memory) | memory is serial anyway; smallest area, easy timing |
| Clock | 10 MHz target, SPI SCK = clk/2 | same as the PWM chip, proven pads |
| Speed | ~40–70 clocks / instruction (SPI read = 8+24+16 bits) | acceptable for a test chip; ~0.2 MIPS |

## ISA (16-bit fixed instructions)
| Format | Bits | Instructions |
|---|---|---|
| R | op[15:12] rd[11:9] rs[8:6] rt[5:3] fn[2:0] | ADD SUB AND OR XOR SLT SLTU, SHL SHR SRA (by rt) |
| I | op rd rs imm6 (signed) | ADDI, LW rd,imm(rs), SW rd,imm(rs), BEQ, BNE |
| U | op rd imm9 | LUI (rd = imm9<<7), ORI-low via ADDI |
| J | op imm12 | JMP (pc-relative), JAL (r7 = pc+1) |
| misc | op rd rs | JR rs, IN rd (GPIO in), OUT rs (GPIO out), HALT |

Exact opcode table to be fixed in v0.2 together with the assembler (python, `tools/asm.py`).

## Pins (draft, ≤ 24 signal pads of the 28-pad frame)
| Signal | Dir | Count |
|---|---|---|
| CLK, RST_N | in | 2 |
| SPI_SCK, SPI_CS_N, SPI_MOSI | out | 3 |
| SPI_MISO | in | 1 |
| GPIO_OUT[7:0] | out | 8 |
| GPIO_IN[3:0] | in | 4 |
| HALTED | out | 1 |
| BOOT_HOLD (keeps CPU in reset so a host can load the SRAM) | in | 1 |
| **Total** | | **20** |

Bring-up: host loads the program into the SPI SRAM while BOOT_HOLD=1 (CPU tri-states nothing: host and CPU share
the SPI bus only while BOOT_HOLD=1, CPU drives SCK/CS_N/MOSI only when BOOT_HOLD=0 — needs an output-enable
or a bus switch; decide in v0.2), releases BOOT_HOLD, watches GPIO_OUT / HALTED.

## Verification plan
1. Self-checking testbench with an SPI SRAM model; programs written with `tools/asm.py`.
2. Python instruction-set model; lockstep compare of register writes per instruction.
3. Directed tests per instruction + a small program set (fibonacci, multiply by shift-add, memory copy, GPIO blink).
4. Gate-level sim at zero / min / typ / max SDF, STA 3 corners, DRC/LVS as on the PWM chip.

## Open questions
- Area: synthesise early; if > budget, drop to 4 registers or a bit-serial ALU.
- SPI bus sharing during boot (output enable via BPT101 bidirectional pads vs external switch).

# Programming CPU16 — ISA encodings, assembler, simulator

Tools: `tools/cpu16.py` (assembler + instruction-set simulator + random program generator, Python 3, no
dependencies). The authoritative behaviour is `docs/SPEC.md` and the RTL; the ISS matches both and is what
the testbench's expected results come from.

## 1. Registers and memory
- `r0` .. `r7`, 16 bits. `r0` always reads 0 and ignores writes. `JAL` writes the return address to `r7`.
- Memory is **word addressed**: 64 K × 16-bit words, program and data in the same space, starting at 0.
- The CPU starts at address 0 after reset / `BOOT_HOLD` release.

## 2. Instruction formats
All instructions are 16 bits; `op` = bits [15:12].
```
R-type   | op 4 | rd 3 | rs 3 | rt 3 | fn 3 |
I6-type  | op 4 | rd 3 | rs 3 |    imm6     |     imm6 signed (-32..31)
I9-type  | op 4 | rd 3 |      imm9          |     imm9 unsigned (0..511)
J-type   | op 4 |          off12            |     off12 signed
```

| op | Mnemonic | Format | Operation |
|---|---|---|---|
| 0 | `add sub and or xor slt sltu mov rd, rs, rt` | R (fn 0..7) | rd = rs OP rt (`mov rd, rs` = rd = rs; slt signed, sltu unsigned → 0/1) |
| 1 | `addi rd, rs, imm6` | I6 | rd = rs + imm6 |
| 2 | `lw rd, imm6(rs)` | I6 | rd = mem[rs + imm6] |
| 3 | `sw rd, imm6(rs)` | I6 | mem[rs + imm6] = rd |
| 4 | `beq rd, rs, label` | I6 | if rd == rs: pc = pc+1 + off6 |
| 5 | `bne rd, rs, label` | I6 | if rd != rs: pc = pc+1 + off6 |
| 6 | `lui rd, imm9` | I9 | rd = imm9 << 7 |
| 7 | `jmp label` | J | pc = pc+1 + off12 |
| 8 | `jal label` | J | r7 = pc+1; pc = pc+1 + off12 |
| 9 | `jr rs` | I6 (rs only) | pc = rs |
| A | `in rd` | rd only | rd = {13'b0, GIO, GPI1, GPI0} |
| B | `out rs` | rs only | GPO = rs[0]; GIO released if rs[1] = 1, pulled low if 0 |
| C | `shl shr sra rd, rs, rt` | R (fn 0/1/2) | rd = rs shifted by rt[3:0] |
| D | `oril rd, imm9` | I9 | rd = rd \| imm9 |
| E | `nop` | — | 0xE000 |
| F | `halt` | — | stop; HALTED pin goes high |

Pseudo-instruction: `li rd, value` → `lui rd, value>>7` + `oril rd, value & 0x7F` (2 words, any 16-bit value).

## 3. Assembler syntax
- One instruction per line; `;` or `#` starts a comment; `label:` before an instruction.
- Numbers: decimal, `0x..`, `0b..` (Python `int(x, 0)`).
- Directives: `.org addr` (set the location counter), `.word value`.
- Branch offsets are checked: `beq/bne` reach −32..+31 words, `jmp/jal` −2048..+2047.

## 4. Using the tool
```bash
# assemble + run on the ISS: writes prog.hex ($readmemh, one word per line) and prog.exp (expected stores)
python3 tools/cpu16.py asm prog.s prog
# random ALU/shift/immediate program (seed, length) that ends by storing all registers
python3 tools/cpu16.py rand 7 40 t_rand_new.s
```
`.exp` lines are `<word addr> <value>` for every word the program stored, plus `10000 <{gio_oen,gpo}>` for the
final output pins. The ISS assumes the testbench pin values GPI0 = 1, GPI1 = 0 and a pull-up on GIO.

## 5. Example: sum 1..10 and show the result on GPO
```asm
        li   r6, 0x0800      ; data area
        addi r1, r0, 10      ; counter
        addi r2, r0, 0       ; sum
loop:   add  r2, r2, r1
        addi r1, r1, -1
        bne  r1, r0, loop
        sw   r2, 0(r6)       ; mem[0x0800] = 55
        addi r3, r0, 3       ; GPO = 1, release GIO
        out  r3
        halt
```
Pipeline notes for hand-written code: no delay slots and no NOPs are needed — forwarding, the load-use
stall and branch flushing are all done in hardware. A taken branch costs 2 squashed fetches.

## 6. Running a program on the real chip
1. Hold `BOOT_HOLD` = 1 (CPU in reset, SPI pins idle: CS_N = 1, SCK = 0).
2. Write the `.hex` words into the 23LC1024 with an external host (byte address = 2 × word address,
   high byte first).
3. Release `BOOT_HOLD`; the CPU fetches from address 0.
4. Wait for `HALTED`, then hold `BOOT_HOLD` again and read the results back from the SRAM.

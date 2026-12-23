# Architecture — CPU16 core (`rtl/cpu16_core.v`)

What the chip does, its pins and the ISA summary are in [`SPEC.md`](SPEC.md). This page explains how the RTL
implements it. The instruction encodings and the assembler are in [`PROGRAMMING.md`](PROGRAMMING.md).

## 1. Big picture
```
           +---------------------------- cpu16_core ----------------------------+
           |   IF        ID           EX             MEM          WB            |
  CLK ---->|  pc  ->  decode +   ->  ALU / shift  ->  load/store ->  reg write  |
 RST_N --->|  f_ir    reg read      branch/jump      (SPI)                       |
 BOOT_HOLD>|   ^          ^  WB bypass   ^ forwarding EX/MEM, MEM/WB              |
           |   |          |              |                                       |
           |   +----- one SPI master (mode 0, SCK = CLK/2), MEM has priority ----|--> SPI_SCK, SPI_CS_N, SPI_MOSI
           |                                                                     |<-- SPI_MISO
 GPI0/1 -->| 2-FF sync -> IN instruction                                         |
 GIO  <--->| 2-FF sync (in) / open-drain enable gio_oen (OUT bit 1)              |--> GPO, HALTED
           +---------------------------------------------------------------------+
                                   |
                          external 23LC1024 SPI SRAM (program + data)
```
- 16-bit data path, 8 registers (`r0` reads as 0), 16-bit word-addressed memory space (64 K words).
- **No on-chip memory**: program and data live in an external SPI SRAM. The host loads it while
  `BOOT_HOLD` = 1, then releases the CPU.
- One clock domain; **synchronous** active-high internal reset `rst`, made from `RST_N & ~BOOT_HOLD`
  through a 2-FF synchroniser.

## 2. Pipeline registers
| Stage boundary | Registers | Notes |
|---|---|---|
| IF | `pc`, `f_ir`, `f_have` | `f_have` = a fetched word is waiting to enter ID |
| IF/ID | `d_v`, `d_ir`, `d_pc1` | `d_pc1` = address of the next instruction |
| ID/EX | `e_v`, `e_ir`, `e_pc1`, `e_a`, `e_b` | operands read in ID (with WB bypass) |
| EX/MEM | `m_v`, `m_we`, `m_wa`, `m_res`, `m_sd`, `m_lw`, `m_sw`, `m_halt`, `m_done` | `m_sd` = store data |
| MEM/WB | `w_v`, `w_we`, `w_wa`, `w_d`, `w_halt` | |
| WB | `rf[1:7]` | written at the clock edge when `w_v && w_we` |

The `*_v` bits mark a valid instruction; a bubble or a squashed instruction is just `v = 0`.

## 3. How the pipeline advances
Everything moves together on one enable:
```
adv = !rst && !halt_r && !busy && !need_mem && (f_have || stopping)
```
- **Memory freeze**: while the SPI master is busy, or a load/store in MEM has not finished, the whole
  pipeline holds. A MEM access always wins over an instruction fetch.
- **Fetch**: when no word is waiting (`!f_have`), the SPI master reads the word at `pc`.
- Because every fetch is an SPI transaction, an instruction costs about one SPI access (~98 clocks)
  plus another one if it is a load/store. Throughput is set by the SPI link, not by the pipeline;
  the pipeline is there to exercise and demonstrate hazard handling in silicon.

## 4. Hazards
| Hazard | Handling | Cost |
|---|---|---|
| RAW, producer in MEM | forward `m_res` into EX (`fwm_a/b`) | none |
| RAW, producer in WB | forward `w_d` into EX (`fww_a/b`) | none |
| RAW, producer writing back while consumer is in ID | write-through bypass of `w_d` in the ID register read | none |
| Load-use (LW in EX, consumer in ID) | `lu_stall`: bubble into EX, IF/ID and PC hold | 1 cycle |
| Taken branch / jump (resolved in EX) | squash IF/ID and the fetched word, load `pc = target` | 2 instructions |
| HALT | when HALT leaves ID, `stopping` is set and fetching stops; nothing younger runs; `HALTED` rises when HALT reaches WB | — |

A load in MEM is never a forwarding source: the load-use stall guarantees the load has reached WB
(`w_d` = loaded data) before its consumer is in EX.

## 5. Execute stage
- ALU (`op 0`, function in bits [2:0]): ADD, SUB, AND, OR, XOR, SLT (signed), SLTU, MOV.
- Shifter (`op C`): SHL, SHR, SRA by `rt[3:0]`. SRA is computed in its own signed wire: inside a `?:` with
  unsigned operands `$signed(A) >>> n` silently becomes a logical shift (Verilog expression-signedness rule,
  caught by a synthesis run and fixed).
- Immediates: imm6 sign-extended (ADDI/LW/SW/branches), imm9 zero-extended (LUI places it at bits 15:7,
  ORIL ORs it into bits 8:0), imm12 sign-extended (JMP/JAL).
- Branch target = `pc+1 + offset`; JR target = register value; JAL writes `pc+1` to `r7`.
- `OUT` updates `GPO` (bit 0) and the GIO open-drain enable (bit 1) when the instruction leaves EX.

## 6. SPI master
- Mode 0, `SCK = CLK/2`, one 48-bit frame per access:
  `{cmd[7:0], 7'b0, word_addr[15:0], 1'b0, data[15:0]}` — i.e. byte address = 2 × word address, big-endian
  words. `cmd` = 0x03 (READ) or 0x02 (WRITE), the 23LC1024's sequential-mode commands.
- MISO is shifted in on the rising SCK edge; the last 16 bits received are the read word.
- Request address/data come directly from frozen pipeline registers, so the master needs no copy.
- With `BOOT_HOLD` = 1 the CPU is in reset: CS_N = 1, SCK = 0, so the host can own the SRAM bus.

## 7. I/O synchronisation
`GPI0`, `GPI1` and the GIO input pass through 2-FF synchronisers and are read by `IN` as
`{13'b0, gio, gpi1, gpi0}`. GIO is open drain: `gio_oen = 0` pulls the pin low, `1` releases it to an
external pull-up.

## 8. History
The first core was multi-cycle (archived as `rtl/archive/cpu16_mc_core.v`). v1.0 is the pipelined core; the
same testbench and programs verify both, since only chip ports are observed.

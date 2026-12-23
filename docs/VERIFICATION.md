# Verification — CPU16

## 1. Method
A golden model in Python (`tools/cpu16.py`, the ISS) runs each test program and writes the expected memory
contents; the Verilog testbench runs the same program on the RTL (or on the gate-level netlist) and compares.
The testbench only looks at **chip ports**, so the identical bench runs on RTL, the synthesised netlist and the
routed netlist with SDF.

```
 prog.s --cpu16.py asm--> prog.hex --> 23LC1024 model --SPI--> cpu16_core --> stores back into the model
               \--ISS--> prog.exp ----------------------------- compare <------------------/
```

## 2. Testbench `tb/tb_cpu16.v`
- 10 MHz clock; behavioural **23LC1024** SPI SRAM (READ 0x03 / WRITE 0x02, mode 0, 20 ns output delay).
- For each program: hold `BOOT_HOLD`, load `<name>.hex`, release, wait for `HALTED` (limit 2 000 000 cycles),
  then check every word in `<name>.exp` and the final `{gio_oen, gpo}`.
- Extra checks at the end: `BOOT_HOLD` returns the SPI bus to idle and clears `HALTED`; no SPI transfer used an
  unknown command.
- Ends with `RESULT: <n> checks, <e> errors` and `ALL TESTS PASSED`.
- `+progdir=<dir>` points at the programs when running from another directory (gate-level runs).

## 3. Test programs (`tb/progs/`)
| Program | Covers |
|---|---|
| `t_alu` | every ALU function and immediate form |
| `t_mem` | loads and stores, offsets |
| `t_branch` | BEQ/BNE taken and not taken, JMP, JAL/JR |
| `t_hazard` | back-to-back RAW through both forwarding paths, load-use stalls (one and two operands), branch on a just-loaded value, store of a fresh result, flush after taken branches, an instruction after HALT that must never run |
| `t_rand1..3` | random ALU/shift/immediate programs from `cpu16.py rand`, all registers stored at the end |

Run on RTL: `iverilog -g2005 -o tb tb/tb_cpu16.v rtl/cpu16_core.v && vvp tb`

## 4. Planned signoff (same set as the PWM tape-out)
Gate-level simulation zero delay + SDF min/typ/max, STA at min/typ/max corners, route violations 0,
KLayout DRC 0 and LVS match on core, chip and final GDS, metal max-width and antenna checks, RTL-vs-netlist
equivalence. Results are recorded in [`TUNING_LOG.md`](TUNING_LOG.md) as runs complete.

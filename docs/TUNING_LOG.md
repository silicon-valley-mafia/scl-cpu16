# Tuning log — every change, why, and what it did

Same rules as scl-i2c-pwm-controller/docs/TUNING_LOG.md: one row per change (run, file, symptom with number,
measured effect with number, lesson). Failed and reverted attempts are recorded too. No SCL PDK values.

| # | Run | Change | Why | Effect | Lesson |
|---|---|---|---|---|---|
| 1 | — | flow imported from scl-i2c-pwm-controller @7b3456fb; `pwm_ctrl.sdc` → `design.sdc` | reuse a flow proven to tape-out | — (still PWM-specific names, to be generalised) | start from what works |
| 2 | — | ISA v0.1 → v0.2: 4-bit op / 3-bit regs, 16 opcodes (R-type ALU w/ 8 fn, ADDI, LW, SW, BEQ, BNE, LUI, JMP, JAL, JR, IN, OUT, SHIFT, ORIL, NOP, HALT); `li` = LUI+ORIL | fits 16-bit encoding with imm6 / imm9 / imm12; every op one decode level | assembler + ISS (`tools/cpu16.py`) run all 6 test programs; ISS results become `.exp` golden files | write the ISS before the RTL: it is the reference model and the test generator |
| 3 | — | serial shifter (1 bit/cycle in S_SHIFT) instead of a barrel shifter | barrel = 4 mux levels × 16 bits ≈ 64 mux2 for a rarely used op | est. −60 cells; shift by n costs n cycles | spend cycles, not area, on rare ops in a multi-cycle CPU |
| 4 | — | pin plan 20 → 12 pins, reusing the PWM pad slots 1–6 and 14–19 exactly (gio = BPT101 open-drain trick, as PWM sda) | pins.tcl / chip.py only need renaming; no new left/right-edge pad work; SPI-SRAM keeps program+data off-chip | flow changes = names only | reuse proven physical geometry; move complexity off-chip |
| 5 | — | flow generalised: env.sh names (cpu16 / cpu16_core / CPUCHIP), run_flow.sh sim → tb_cpu16.v, DESIGN_TAG CPU16, all `read_sdc` → design.sdc, scalar `gls_wrap.v`, flow.yml private repo + sim + GLS (`+progdir`), SDC false-path on boot_hold | flow still pointed at PWM names | — (measured in syn1) | keep design-specific names in env.sh only |
| 6 | syn1 | first Actions run, stages `sim synth` | RTL never compiled before (no iverilog in the authoring sandbox) | sim: 6 programs, **103 checks, 0 errors** on first compile; synth: **1964 cells, 225 FF** (PWM: 1402 logic cells / 195 FF) — fits the die | ISS-generated golden files + random programs caught nothing because the RTL was written against the same spec table; keep random seeds growing |
| 7 | pnr1 | first full flow (fp → tapeout) + gls + stacorners, PWM settings unchanged | see whether a 1.2× bigger netlist closes with the PWM recipe | **FAIL at place**: GPL-0302, util 75.03% vs target density 0.50 (suggested 0.76); ~half the core area is taken by non-placeable PDN/blockage area | the PWM density was set for a smaller netlist; density must exceed real utilisation |
| 8 | pnr2 | `PL_TARGET_DENSITY=0.80` (via extra_env, env.sh default unchanged) | GPL-0302 suggested ≥0.76 | pending | watch 2-metal routing congestion at this density |

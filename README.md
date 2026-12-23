# scl-cpu16 — 16-bit CPU on SCL 0.8 µm CP8D

A small 16-bit load/store CPU with a classic 5-stage pipeline (IF/ID/EX/MEM/WB, forwarding, load-use stall,
branch flush), built for the SCL CP8D 0.8 µm process with an open flow (Yosys, OpenROAD/OpenLane 1, KLayout,
Icarus). Program and data live in an external SPI SRAM (23LC1024), so the chip is only the core plus a few I/O
pins.

**Status:** spec v1.0 (pipelined core) passes RTL simulation (7 programs); physical design on the SCL
4 mm × 4 mm pad frame is in progress. The flow is the one proven to tape-out in
[scl-i2c-pwm-controller](https://github.com/silicon-valley-mafia/scl-i2c-pwm-controller).

## Documentation
| Doc | Read it for |
|---|---|
| [`docs/SPEC.md`](docs/SPEC.md) | features, pins, ISA summary, board bring-up |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | pipeline, hazards, SPI master, I/O |
| [`docs/PROGRAMMING.md`](docs/PROGRAMMING.md) | instruction encodings, assembler, ISS, example program |
| [`docs/VERIFICATION.md`](docs/VERIFICATION.md) | testbench, SRAM model, test programs |
| [`docs/FLOW.md`](docs/FLOW.md) | running the flow, 4 mm frame settings, live progress, route rule |
| [`docs/TUNING_LOG.md`](docs/TUNING_LOG.md) | every flow/RTL change and its measured effect |
| [`docs/pdk-tree.txt`](docs/pdk-tree.txt) | file layout of the SCL kit the flow expects (no kit contents) |

## Repository
| Path | Contents |
|---|---|
| `rtl/` | `cpu16_core.v` (v1.0 pipeline); `archive/` = earlier multi-cycle core |
| `tb/` | `tb_cpu16.v` + `progs/` (`.s` source, `.hex` image, `.exp` expected results) |
| `tools/` | `cpu16.py` — assembler, ISS, random program generator |
| `flow/` | `run_flow.sh`, `env.sh`, OpenROAD/Yosys/KLayout scripts, SDC |
| `.github/workflows/flow.yml` | the flow on GitHub Actions with live progress |

## Quick start (no PDK needed)
```bash
iverilog -g2005 -o tb tb/tb_cpu16.v rtl/cpu16_core.v && vvp tb      # expect ALL TESTS PASSED
python3 tools/cpu16.py asm tb/progs/t_hazard.s /tmp/t_hazard         # assemble + ISS
```

No SCL PDK files are stored in this repository.

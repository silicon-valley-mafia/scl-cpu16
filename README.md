# scl-cpu16 — 16-bit CPU on SCL 0.8 µm CP8D

A small 16-bit load/store CPU taped out (target) on the SCL CP8D 0.8 µm process with an open flow
(Yosys, OpenROAD/OpenLane 1, KLayout, Icarus). Program and data live in an external SPI SRAM, so the chip
itself is only the core plus peripherals. Spec: [`docs/SPEC.md`](docs/SPEC.md).
Every flow/RTL change and its measured effect: [`docs/TUNING_LOG.md`](docs/TUNING_LOG.md).

Status: **spec v0.1, flow imported from [scl-i2c-pwm-controller](https://github.com/silicon-valley-mafia/scl-i2c-pwm-controller)** (proven to tape-out there).

## Reproduce
The flow runs in this repo's GitHub Actions (`flow.yml`). It needs a `KIT_PAT` secret that can read the
licensed SCL PDK; results go to a private repo. Without the PDK you can still run the RTL simulation:
```bash
iverilog -g2005 -o tb tb/tb_cpu16.v rtl/*.v && vvp tb
```
No SCL PDK files are stored in this repository.

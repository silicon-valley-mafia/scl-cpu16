# Implementation flow — CPU16

The flow is the one proven to tape-out in
[scl-i2c-pwm-controller](https://github.com/silicon-valley-mafia/scl-i2c-pwm-controller) (see its
`docs/FLOW.md` for the stage-by-stage description). This page covers what is different for CPU16 and how to
run and watch it. The SCL PDK is never in this repo; [`pdk-tree.txt`](pdk-tree.txt) shows the kit's file
layout that `flow/env.sh` expects.

## 1. Running it
**GitHub Actions** (the normal way): *Actions → SCL CP8D flow → Run workflow* with `stages` and `tag`.
The job needs a `KIT_PAT` secret that can read the licensed kit; all outputs go to the maintainer's private
repo because they contain SCL cell data.

**Locally** (docker/podman, own kit copy):
```bash
SCL_KIT=/path/to/folder/holding/SCL_CP8D_PDK_v1 \
  bash flow/run_local.sh r1 "synth fp pdn place cts route sta gds drc lvs chip chipdrc chiplvs"
```

## 2. Stages
`sim synth fp pdn place cts route sta gds drc lvs frame chip chipdrc chiplvs shots tapeout`, plus the extra
checks `equiv stacorners stawire power antenna maxwidth gdscmp`. On Actions, RTL sim and gate-level sim
(`gls`) run on the runner host (Icarus is not in the OpenLane image).

## 3. CPU16-specific settings (`flow/env.sh`)
| Variable | Default | Meaning |
|---|---|---|
| `FRAME_MM` | `5` | SCL pad frame: `3`, `4` or `5` mm square (5 mm = largest SCL frame, 44 signal slots) |
| `DIE_AREA` | `0 0 4380 4380` (5 mm) / `0 0 3380 3380` (4 mm) / `0 0 2380 2380` (3 mm) | core block = frame opening − 10 µm |
| `CORE_AREA` | `110 80 3270 3300` / `110 80 2270 2300` | x margin 110 µm keeps the PDN rings inside the block |
| `PL_TARGET_DENSITY` | `0.60` | must exceed the placed utilisation |
| `CLOCK_PERIOD` | `100` ns | 10 MHz target |
| `CHIP_TOP` | `CPUCHIP` | chip top cell; becomes the silicon number at tape-out |
| `RTL_FILES` | `rtl/cpu16_core.v` | |

Why 5 mm: the pipelined core (~2600 cells, ~360 flip-flops) is about twice the PWM design, and with only
two routing layers (metal1/metal2) routing space, not cell area, is the limit. On the 4 mm core the detailed
router stalled at ~22 000 violations (TUNING_LOG #20); the 5 mm core has ~1.7× the area and is run at
`PL_TARGET_DENSITY=0.35`.

## 4. Watching a run (live progress)
Flows are never run quietly.
- The Actions log step **"Run flow (live progress)"** prints stage banners and filtered progress lines from
  the console *and* from the stage log that is currently being written (`logs/<stage>.log`), e.g. router
  iterations (`DRT-0195` / `DRT-0199 Number of violations`).
- Every 10 minutes a heartbeat (elapsed time, stage, active log, last router lines, log tails) is pushed to
  the private repo's `progress` branch, so detail that may contain PDK-derived numbers stays private.
- A workflow file change only applies to runs dispatched after it.

## 5. Route decision rule (2-metal routing)
Watch `Number of violations` per detailed-route iteration:
- falling steadily → let it finish;
- flat or rising after ~5 iterations, or pin-access errors (`DRT-0085`) → cancel and retune
  (lower density, cell padding, thinner PDN), and log the change in [`TUNING_LOG.md`](TUNING_LOG.md).

## 5a. Untested on the 4 mm frame (check on the first full run)
Pad orientation and strap offsets on the bottom/top edges, PVSS pad names/edges, ground-ring continuity at the
top/bottom power pads, and that the slot map reports 32 signal slots.

## 6. Every change is logged
Each flow/RTL change, why it was made and its measured effect is a row in [`TUNING_LOG.md`](TUNING_LOG.md).

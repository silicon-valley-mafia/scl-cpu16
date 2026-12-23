# Tuning log — every change, why, and what it did

Same rules as scl-i2c-pwm-controller/docs/TUNING_LOG.md: one row per change (run, file, symptom with number,
measured effect with number, lesson). Failed and reverted attempts are recorded too. No SCL PDK values.

| # | Run | Change | Why | Effect | Lesson |
|---|---|---|---|---|---|
| 1 | — | flow imported from scl-i2c-pwm-controller @7b3456fb; `pwm_ctrl.sdc` → `design.sdc` | reuse a flow proven to tape-out | — (still PWM-specific names, to be generalised) | start from what works |

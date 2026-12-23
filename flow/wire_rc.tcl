# wire_rc.tcl -- wire model for resizer repair on CP8D (own file; kit untouched)
# CP8D ships no usable wire RC: tech LEF CPERSQDIST ~1000x too large, openrcx deck R=C=0.
# Zero model (default, = signoff SPEF model): fixes real pin-load slew/fanout DRVs only.
# Estimated model (WIRE_RC=on), min-width wires, from SCL's own Magic tech (CP8D extract section):
#   C: m1 29 aF/um2*1.7um + 2*42 aF/um = 133 aF/um ; m2 14*2.0 + 2*40 = 108 aF/um -> 1.2e-4 pF/um (m1/m2 mix)
#   R: LEF RPERSQ m1 0.07 ohm/sq / 1.7 um = 4.12e-5 kohm/um (m2 is lower; pessimistic)
#   Units = liberty units (pF, kohm) per um. Estimate, not signoff.
# When is it applied?
#   WIRE_RC=on                 -> timing optimisation (opt_timing.tcl sets WIRE_FOR_TIMING 1) + sta_wire.tcl
#   WIRE_RC=on WIRE_RC_DRV=on  -> also DRV repair_design. opt_on (2026-12-22) did this: router never finished
#                                 (>30 min, cancelled) -- same failure class as sig4 (2.46e-4 -> 1453 buffers).
set _won [expr {[info exists ::env(WIRE_RC)] && $::env(WIRE_RC) eq "on"}]
set _drv [expr {[info exists ::env(WIRE_RC_DRV)] && $::env(WIRE_RC_DRV) eq "on"}]
set _tim [expr {[info exists WIRE_FOR_TIMING] && $WIRE_FOR_TIMING}]
if {$_won && ($_drv || $_tim)} {
    set_wire_rc -signal -resistance 4.12e-5 -capacitance 1.2e-4
    set_wire_rc -clock  -resistance 4.12e-5 -capacitance 1.2e-4
    puts "wire_rc: ESTIMATED R 4.12e-5 kohm/um, C 1.2e-4 pF/um"
} else {
    set_wire_rc -signal -resistance 0 -capacitance 0
    set_wire_rc -clock  -resistance 0 -capacitance 0
    puts "wire_rc: zero"
}

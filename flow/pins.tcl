# pins.tcl -- core pins placed exactly under the 3 mm frame pad pins (sourced by floorplan.tcl)
# Core block origin sits at CHIP_OFFSET (310,310) inside the frame opening 304.9..2695.1.
# x = pad slot origin + pad-pin centre (pads_cp8d.lef) - 310, snapped to the metal2 track grid.
#   bottom edge (frame m0, PAD1..PAD6): IPSH00 OUT1 centre 224.15; BPT101 CORE1 208.275, IO..CORE span 251.45..263.0
#   top edge    (frame r0, PAD19..PAD14): OTPD02 IN1 centre 183.45; IPSH00 OUT1 224.15
# Signals stay off the left/right edges: the pdn rings sit there and the PVSS01 ground straps land there.
proc snap2 {x} { return [expr {1.95 + 3.9 * round(($x - 1.95) / 3.9)}] }
set die_y [lindex $::env(DIE_AREA) 3]
set B { clk 265.10  rst_n 615.10  scl_in 965.10  sda_in 1299.225  sda_oen 1348.175  addr_sel[0] 1665.10  addr_sel[1] 2015.10 }
set T { pwm[0] 224.40  pwm[1] 574.40  pwm[2] 924.40  pwm[3] 1274.40  irq_n 1624.40  fault_n 2015.10 }
foreach {p x} $B {
    place_pin -pin_name $p -layer metal2 -location [list [snap2 $x] 0] -force_to_die_boundary
}
foreach {p x} $T {
    place_pin -pin_name $p -layer metal2 -location [list [snap2 $x] $die_y] -force_to_die_boundary
}

# pins.tcl -- core pins placed exactly under the frame pad pins (3, 4 or 5 mm, FRAME_MM) (sourced by floorplan.tcl)
# Core block origin sits at CHIP_OFFSET (310,310) inside the frame opening 304.9..(FRAME_MM*1000-304.9).
# x = pad slot origin + pad-pin centre (pads_cp8d.lef) - 310, snapped to the metal2 track grid.
#   bottom edge (frame m0, PAD1..PAD6): IPSH00 OUT1 centre 224.15; BPT101 CORE1 208.275, IO..CORE span 251.45..263.0
#   top edge    (frame r0, PAD19..PAD14): OTPD02 IN1 centre 183.45; IPSH00 OUT1 224.15
# Signals stay off the left/right edges: the pdn rings sit there and the PVSS01 ground straps land there.
proc snap2 {x} { return [expr {1.95 + 3.9 * round(($x - 1.95) / 3.9)}] }
set die_y [lindex $::env(DIE_AREA) 3]
if {$::env(FRAME_MM) == 3} {
    set B { clk 265.10  rst_n 615.10  spi_miso 965.10  gio_in 1299.225  gio_oen 1348.175  boot_hold 1665.10  gpi0 2015.10 }
    set T { spi_sck 224.40  spi_cs_n 574.40  spi_mosi 924.40  halted 1274.40  gpo 1624.40  gpi1 2015.10 }
} elseif {$::env(FRAME_MM) == 5} {
    # 5 mm frame (measured, run frame5): 11 signal slots per edge at 350.95 700.95 1050.95 1400.95 2100.95 2450.95
    # 2800.95 3500.95 3850.95 4200.95 4550.95 (1750 / 3150 = PVDD/PVSS); 44 signal slots in all
    set B { clk 265.10  rst_n 615.10  spi_miso 965.10  gio_in 1299.225  gio_oen 1348.175  boot_hold 2015.10  gpi0 2365.10 }
    set T { spi_sck 224.40  spi_cs_n 574.40  spi_mosi 924.40  halted 1274.40  gpo 1974.40  gpi1 2365.10 }
} else {
    # 4 mm frame signal slots per edge (x): 350.95 700.95 1050.95 1750.95 2100.95 2800.95 3150.95 3500.95 (1400/2450 = power)
    set B { clk 265.10  rst_n 615.10  spi_miso 965.10  gio_in 1649.225  gio_oen 1698.175  boot_hold 2015.10  gpi0 2715.10 }
    set T { spi_sck 224.40  spi_cs_n 574.40  spi_mosi 924.40  halted 1624.40  gpo 1974.40  gpi1 2715.10 }
}
foreach {p x} $B {
    place_pin -pin_name $p -layer metal2 -location [list [snap2 $x] 0] -force_to_die_boundary
}
foreach {p x} $T {
    place_pin -pin_name $p -layer metal2 -location [list [snap2 $x] $die_y] -force_to_die_boundary
}

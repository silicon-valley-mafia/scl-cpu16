# sta_corners.tcl -- STA of the routed core at the kit's three library corners (cp8d_core_min/typ/max.lib).
# Same SDC and SPEF as sta.tcl (SCL RC data are known-defective: parasitics are indicative).
# (this OpenROAD build has no report_worst_slack -corner: worst paths come from report_checks -corner)
set R $::env(RUN_DIR)/results
set N $::env(DESIGN_NAME)
set rpt $::env(RUN_DIR)/reports
set L $::env(LIBDIR)/lib
define_corners min typ max
foreach c {min typ max} { read_liberty -corner $c $L/cp8d_core_$c.lib }
read_lef $::env(TECHLEF)
read_lef $::env(LIBDIR)/lef/core_cp8d.lef
read_lef $::env(LIBDIR)/lef/pads_cp8d.lef
read_lef $::env(LIBDIR)/lef/corner_cp8d.lef
read_db $R/routing/${N}_rt.odb
read_sdc $::env(DESIGN_DIR)/flow/pwm_ctrl.sdc
set_propagated_clock [all_clocks]
set spef $R/routing/${N}_rt.spef
set out [open $rpt/sta_corners.txt w]
if {[file exists $spef]} {
    foreach c {min typ max} { if {[catch {read_spef -corner $c $spef} e]} { puts $out "spef ($c): $e" } }
    puts $out "parasitics : $spef (SCL openrcx model; indicative)"
} else { puts $out "parasitics : none (no SPEF)" }
puts $out "clock      : clk 100 ns (10 MHz), uncertainty 1 ns; libs cp8d_core_{min,typ,max}.lib"
close $out
foreach c {min typ max} {
    report_checks -path_delay max -corner $c -fields {slew cap} -digits 3 > $rpt/sta_setup_$c.rpt
    report_checks -path_delay min -corner $c -digits 3 > $rpt/sta_hold_$c.rpt
    if {[catch {write_sdf -corner $c $R/routing/${N}_rt_$c.sdf} e]} { puts "sdf ($c): $e" }
}
report_check_types -max_slew -max_capacitance -max_fanout -violators > $rpt/sta_corners_drv.rpt

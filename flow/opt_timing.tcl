# opt_timing.tcl -- OPT=1 critical-path push (sourced by place.tcl / cts.tcl)
# The 100 ns signoff clock has +60 ns slack, so the resizer never touches the critical path.
# Repair against a tighter target (OPT_PERIOD, default 25 ns), then re-read the signoff SDC.
# IO delays during the push = OPT_IO_FRAC * period (default 0): with 20% the flop->pad paths
# (0.5 pF pad load, unfixable) were the worst endpoints and repair_timing gave up (opt_off2).
# OPT_HOLD (Tcl var) = 1 -> also repair hold afterwards (post-CTS).
# WIRE_RC=on -> this step (and hold repair) sees the estimated wire RC; zero model restored at the end.
# to2: OpenROAD segfaulted in multithreaded STA (sta::DispatchQueue) right after repair_timing -setup.
catch {set_thread_count 1}
set WIRE_FOR_TIMING 1
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
set P [expr {[info exists ::env(OPT_PERIOD)] ? $::env(OPT_PERIOD) : 25}]
set io [expr {([info exists ::env(OPT_IO_FRAC)] ? $::env(OPT_IO_FRAC) : 0) * $P}]
create_clock -name clk -period $P [get_ports clk]
set_clock_uncertainty 1.0 [get_clocks clk]
set_input_delay  $io -clock clk [delete_from_list [all_inputs] [get_ports clk]]
set_output_delay $io -clock clk [all_outputs]
set_propagated_clock [all_clocks]
estimate_parasitics -placement
puts "OPT: target period $P ns, IO delay $io ns -- before repair_timing"
report_worst_slack -max
report_tns
report_checks -path_delay max -from [all_registers -clock_pins] -to [all_registers -data_pins] -digits 3
repair_timing -setup
estimate_parasitics -placement
puts "OPT: after repair_timing -setup (target $P ns)"
report_worst_slack -max
report_tns
report_checks -path_delay max -from [all_registers -clock_pins] -to [all_registers -data_pins] -digits 3
read_sdc $::env(DESIGN_DIR)/flow/design.sdc
set_propagated_clock [all_clocks]
estimate_parasitics -placement
# OPT_SETUP_MARGIN (ns, default 0 = off): repair runs on the typ library only, but the max corner is ~1.3x slower.
# to1/to3: typ +21.1 ns vs max -0.585 ns, so ask typ for >= margin slack on the real 100 ns SDC.
if {[info exists ::env(OPT_SETUP_MARGIN)] && $::env(OPT_SETUP_MARGIN) > 0} {
    # to4: repair stalled on flop->pad paths (0.5 pF load, unfixable, typ +21.1) and never reached the
    # 58-cell reg->reg path. Give IO paths huge slack during this repair; read_sdc below restores them.
    set_input_delay  -60 -clock clk [delete_from_list [all_inputs] [get_ports clk]]
    set_output_delay -60 -clock clk [all_outputs]
    estimate_parasitics -placement
    repair_timing -setup -setup_margin $::env(OPT_SETUP_MARGIN)
    read_sdc $::env(DESIGN_DIR)/flow/design.sdc
    set_propagated_clock [all_clocks]
    estimate_parasitics -placement
    puts "OPT: after repair_timing -setup -setup_margin $::env(OPT_SETUP_MARGIN) (signoff SDC)"
    report_worst_slack -max
}
# to7: with WIRE_RC=on the hold repair saw extra wire delay and skipped real min-corner violations.
# Hold is a short-path problem -> repair it on the zero model that signoff (SPEF) uses.
set WIRE_FOR_TIMING 0
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
estimate_parasitics -placement
if {[info exists OPT_HOLD] && $OPT_HOLD} {
    # OPT_HOLD_MARGIN (ns, default 0): repair runs on the typ library; the min corner is faster, so keep extra hold margin
    repair_timing -hold -hold_margin [expr {[info exists ::env(OPT_HOLD_MARGIN)] ? $::env(OPT_HOLD_MARGIN) : 0}]
    estimate_parasitics -placement
}
puts "OPT: back on signoff SDC (100 ns)"
report_worst_slack -max
report_worst_slack -min
set WIRE_FOR_TIMING 0
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
estimate_parasitics -placement

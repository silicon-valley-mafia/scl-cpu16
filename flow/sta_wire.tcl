# sta_wire.tcl -- 3-corner STA of the routed core, wire RC OFF (zero = signoff SPEF model) and ON
# (estimated, wire_rc.tcl; estimate_parasitics -placement = Steiner wires). Reports the worst path over
# all paths AND reg->reg only (the core limit; IO paths depend on the 20 ns SDC IO budgets + 0.5 pF pads).
# SRC_RUN = run dir whose routed odb is analysed (default RUN_DIR) -> lets a run measure an older run.
set SRC [expr {[info exists ::env(SRC_RUN)] ? $::env(SRC_RUN) : $::env(RUN_DIR)}]
set N $::env(DESIGN_NAME)
set rpt $::env(RUN_DIR)/reports
file mkdir $rpt
set L $::env(LIBDIR)/lib
define_corners min typ max
foreach c {min typ max} { read_liberty -corner $c $L/cp8d_core_$c.lib }
read_lef $::env(TECHLEF)
read_lef $::env(LIBDIR)/lef/core_cp8d.lef
read_lef $::env(LIBDIR)/lef/pads_cp8d.lef
read_lef $::env(LIBDIR)/lef/corner_cp8d.lef
read_db $SRC/results/routing/${N}_rt.odb
read_sdc $::env(DESIGN_DIR)/flow/pwm_ctrl.sdc
set_propagated_clock [all_clocks]
set ::env(WIRE_RC) on
proc slack_of {f} {
    set fh [open $f]; set t [read $fh]; close $fh
    if {[regexp {([-0-9.]+)\s+slack} $t -> x]} { return $x }
    return NA
}
proc fmax {s} { if {$s eq "NA"} { return NA }; return [format %.1f [expr {1000.0 / (100.0 - $s)}]] }
set out [open $rpt/sta_wire.txt w]
puts $out "STA, wire RC OFF (zero) vs ON (estimated R 4.12e-5 kohm/um, C 1.2e-4 pF/um, placement Steiner wires)"
puts $out "design odb : $SRC/results/routing/${N}_rt.odb"
puts $out "clock      : clk 100 ns, uncertainty 1 ns, IO delays 20 ns, output load 0.5 pF"
puts $out [format "%-4s %-5s %10s %8s %10s %8s %10s" wire corner all_setup all_MHz r2r_setup r2r_MHz hold]
foreach mode {off on} {
    set WIRE_FOR_TIMING [expr {$mode eq "on"}]
    source $::env(DESIGN_DIR)/flow/wire_rc.tcl
    estimate_parasitics -placement
    foreach c {min typ max} {
        set b $rpt/sta_wire_${mode}_$c
        report_checks -path_delay max -corner $c -fields {slew cap} -digits 3 > ${b}_setup.rpt
        report_checks -path_delay max -corner $c -from [all_registers -clock_pins] -to [all_registers -data_pins] \
            -fields {slew cap} -digits 3 > ${b}_r2r.rpt
        report_checks -path_delay min -corner $c -digits 3 > ${b}_hold.rpt
        set s [slack_of ${b}_setup.rpt]; set r [slack_of ${b}_r2r.rpt]; set h [slack_of ${b}_hold.rpt]
        puts $out [format "%-4s %-5s %10s %8s %10s %8s %10s" $mode $c $s [fmax $s] $r [fmax $r] $h]
    }
}
puts $out "(MHz = 1000/(100 - setup slack); r2r = flop->flop only, the core's own limit)"
close $out
report_check_types -max_slew -max_capacitance -violators > $rpt/sta_wire_drv.rpt

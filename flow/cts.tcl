# cts.tcl -- SCL cts_cp8d.tcl (inverter clock tree) + post-CTS DRV repair + fillers
# NOTE: CDRI01 as root_buf segfaults TritonCTS characterization (sig6) -- keep INVR05.
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/placement/${N}_pl.odb
read_sdc $::env(DESIGN_DIR)/flow/design.sdc
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
set_dont_use {CDRI00 CDRI01 DELY00 TBUF00 TBUF01 TINV00 TINV01 TRAN00}
set_propagated_clock [all_clocks]
clock_tree_synthesis -root_buf INVR05 -buf_list "INVR02 INVR03 INVR04 INVR05" -sink_clustering_enable
estimate_parasitics -placement
repair_clock_nets
set drv_m [expr {[info exists ::env(DRV_MARGIN)] ? $::env(DRV_MARGIN) : 0}]
if {$drv_m > 0} { repair_design -slew_margin $drv_m -cap_margin $drv_m } else { repair_design }
if {[info exists ::env(OPT)] && $::env(OPT)} { set OPT_HOLD 1; source $::env(DESIGN_DIR)/flow/opt_timing.tcl }
detailed_placement
estimate_parasitics -placement
report_check_types -max_slew -max_capacitance -max_fanout -violators
filler_placement -prefix FILLER [list FILLER1 FILLER2 FILLER3 FILLER4 FILLER5 FILLER6]
check_placement
write_def $R/cts/${N}_cts.def
write_db  $R/cts/${N}_cts.odb

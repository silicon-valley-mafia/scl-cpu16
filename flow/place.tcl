# place.tcl -- SCL placement_cp8d.tcl + resizer DRV repair (max slew/cap/fanout)
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/floorplan/${N}_pdn.odb
read_sdc $::env(DESIGN_DIR)/flow/design.sdc
set_thread_count 2
global_placement -density $::env(PL_TARGET_DENSITY) -pad_left 1 -pad_right 1
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
estimate_parasitics -placement
set_dont_use {CDRI00 CDRI01 DELY00 TBUF00 TBUF01 TINV00 TINV01 TRAN00}
# BUF_OUT=1: a buffer (not a state flop) drives each output pad (to4: 6 flops over max cap into the 0.5 pF port load)
if {[info exists ::env(BUF_OUT)] && $::env(BUF_OUT)} { buffer_ports -outputs }
# DRV_MARGIN (%): placement sees zero wire RC; signoff SPEF adds wire load (to4: _3287_/IN1 slew 2.49 typ / 4.46 max)
set drv_m [expr {[info exists ::env(DRV_MARGIN)] ? $::env(DRV_MARGIN) : 0}]
if {$drv_m > 0} { repair_design -slew_margin $drv_m -cap_margin $drv_m } else { repair_design }
if {[info exists ::env(OPT)] && $::env(OPT)} { set OPT_HOLD 0; source $::env(DESIGN_DIR)/flow/opt_timing.tcl }
detailed_placement
check_placement -verbose
report_check_types -max_slew -max_capacitance -max_fanout -violators
write_def $R/placement/${N}_pl.def
write_db  $R/placement/${N}_pl.odb

# place.tcl -- SCL placement_cp8d.tcl + resizer DRV repair (max slew/cap/fanout)
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/floorplan/${N}_pdn.odb
read_sdc $::env(DESIGN_DIR)/flow/pwm_ctrl.sdc
set_thread_count 2
global_placement -density $::env(PL_TARGET_DENSITY) -pad_left 1 -pad_right 1
source $::env(DESIGN_DIR)/flow/wire_rc.tcl
estimate_parasitics -placement
set_dont_use {CDRI00 CDRI01 DELY00 TBUF00 TBUF01 TINV00 TINV01 TRAN00}
repair_design
if {[info exists ::env(OPT)] && $::env(OPT)} { set OPT_HOLD 0; source $::env(DESIGN_DIR)/flow/opt_timing.tcl }
detailed_placement
check_placement -verbose
report_check_types -max_slew -max_capacitance -max_fanout -violators
write_def $R/placement/${N}_pl.def
write_db  $R/placement/${N}_pl.odb

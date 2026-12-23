# sta.tcl -- RCX + STA (SCL rcx_cp8d.tcl + run_sta.tcl). NOTE: SCL RC data are known-defective; timing is indicative.
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/routing/${N}_rt.odb
catch { define_process_corner -ext_model_index 0 X
        extract_parasitics -ext_model_file $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openrcx/scl800.rcx.lib
        write_spef $R/routing/${N}_rt.spef }
read_sdc $::env(DESIGN_DIR)/flow/pwm_ctrl.sdc
set_propagated_clock [all_clocks]
catch { read_spef $R/routing/${N}_rt.spef }
set rpt $::env(RUN_DIR)/reports
report_checks -path_delay max -fields {slew cap input_pins} -digits 3 > $rpt/sta_setup.rpt
report_checks -path_delay min -digits 3 > $rpt/sta_hold.rpt
report_worst_slack -max > $rpt/sta_wns.rpt
report_worst_slack -min >> $rpt/sta_wns.rpt
report_tns >> $rpt/sta_wns.rpt
report_check_types -max_slew -max_capacitance -violators > $rpt/sta_drv.rpt
sta::redirect_file_begin $rpt/area.rpt
report_design_area
sta::redirect_file_end
write_sdf $R/routing/${N}_rt.sdf

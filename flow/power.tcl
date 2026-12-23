# power.tcl -- power estimate + static IR drop of the core power grid (OpenROAD report_power / PDNSim).
# Activity is an ASSUMPTION (20 % input toggle per clock, OpenSTA propagation); metal R from the kit tech LEF
# (metal1 0.07, metal2 0.04 ohm/sq, via 0.3375 ohm). Supply 5 V (CP8D typical).
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/routing/${N}_rt.odb
read_sdc $::env(DESIGN_DIR)/flow/pwm_ctrl.sdc
set_propagated_clock [all_clocks]
catch { read_spef $R/routing/${N}_rt.spef }
set rpt $::env(RUN_DIR)/reports
if {[catch {set_power_activity -input -activity 0.2} e]} { puts "activity: $e" }
report_power > $rpt/power.rpt
report_power -digits 6
# PDNSim reads R from the in-memory DB; the kit LEF R values are not loaded there, so set them in memory only (kit untouched)
set tech [[ord::get_db] getTech]
foreach {ln r} {metal1 0.07 metal2 0.04 via 0.3375} {
    set l [$tech findLayer $ln]
    if {$l ne "NULL" && $l ne ""} { $l setResistance $r; puts "layer $ln R = $r" } else { puts "layer $ln not found" }
}
foreach net {VDD GROUND} v {5.0 0.0} {
    if {[catch {set_pdnsim_net_voltage -net $net -voltage $v} e]} { puts "PDNSIM voltage $net: $e" }
    if {[catch {analyze_power_grid -net $net -outfile $rpt/ir_$net.csv} e]} { puts "PDNSIM $net: $e" }
}

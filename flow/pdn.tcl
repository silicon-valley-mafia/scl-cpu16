# pdn.tcl -- SCL pdn_cp8d.tcl: metal1 follow-pin rails + metal1/metal2 core ring
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/floorplan/${N}.odb
add_global_connection -net VDD -pin_pattern VDD -power
add_global_connection -net GROUND -pin_pattern GROUND -ground
global_connect
set_voltage_domain -name CORE -power VDD -ground GROUND
define_pdn_grid -name Core_1 -voltage_domain CORE -pins metal2
add_pdn_stripe -grid Core_1 -layer metal1 -width 7.0 -followpins -extend_to_core_ring
add_pdn_connect -grid Core_1 -layers {metal1 metal2}
add_pdn_ring -grid Core_1 -layer {metal1 metal2} -widths {20 20} -spacings {3 3} -core_offsets {30 30}
pdngen
write_def $R/floorplan/${N}_pdn.def
write_db  $R/floorplan/${N}_pdn.odb

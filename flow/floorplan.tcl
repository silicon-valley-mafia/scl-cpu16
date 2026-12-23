# floorplan.tcl -- SCL floorplan_cp8d.tcl + alternating-row deletion (keeps 32.35 um cells from overlapping)
source $::env(DESIGN_DIR)/flow/common.tcl
read_verilog $R/synthesis/${N}_sys.v
link_design $::env(DESIGN_TOP_CELL_NAME)
initialize_floorplan -site $::env(PLACE_SITE) -die_area $::env(DIE_AREA) -core_area $::env(CORE_AREA)
set count 0
foreach row [[ord::get_db_block] getRows] {
    if { [expr $count % 2] != 0 } { odb::dbRow_destroy $row }
    incr count
}
puts "rows kept: [llength [[ord::get_db_block] getRows]]"
make_tracks metal1 -x_offset 0 -x_pitch 3.7 -y_offset 0 -y_pitch 3.7
make_tracks metal2 -x_offset 1.95 -x_pitch 3.9 -y_offset 0 -y_pitch 3.9
if { [file exists $::env(DESIGN_DIR)/flow/pins.tcl] } {
    source $::env(DESIGN_DIR)/flow/pins.tcl
} else {
    place_pins -hor_layers metal1 -ver_layers metal2 -min_distance 20
}
write_def $R/floorplan/${N}.def
write_db  $R/floorplan/${N}.odb

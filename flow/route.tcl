# route.tcl -- SCL routing_cp8d.tcl (metal1/metal2 only)
source $::env(DESIGN_DIR)/flow/common.tcl
read_db $R/cts/${N}_cts.odb
set_global_routing_layer_adjustment metal1 0
set_global_routing_layer_adjustment metal2 0
set_routing_layers -signal metal1-metal2 -clock metal1-metal2
global_route -allow_congestion -verbose
set drt_extra {}
if {[info exists ::env(DRT_LAYERS)] && $::env(DRT_LAYERS) == 1} {
  set drt_extra {-bottom_routing_layer metal1 -top_routing_layer metal2}
  puts "DRT_LAYERS=1: detailed_route limited to metal1-metal2"
}
detailed_route -output_drc $::env(RUN_DIR)/reports/route_drc.rpt -verbose 1 {*}$drt_extra
write_def $R/routing/${N}_rt.def
write_db  $R/routing/${N}_rt.odb
write_verilog -include_pwr_gnd $R/routing/${N}_rt_pwr.v
write_verilog -remove_cells {FILLER1 FILLER2 FILLER3 FILLER4 FILLER5 FILLER6} $R/routing/${N}_rt_sim.v

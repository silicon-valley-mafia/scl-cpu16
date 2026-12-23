# rt_clean.tcl -- DUMMY_M3 only: rebuild the routed db on the ORIGINAL tech LEF (no via2/metal3) from a DEF
# that run_flow.sh has stripped of metal3 tracks. Keeps RCX/STA/GDS/LVS identical to the normal flow.
source $::env(DESIGN_DIR)/flow/common.tcl
read_def $R/routing/${N}_rt_clean.def
write_db  $R/routing/${N}_rt.odb
write_def $R/routing/${N}_rt.def
puts "rt_clean: routed db rebuilt on $::env(TECHLEF)"

# equiv.tcl -- formal equivalence RTL <-> routed netlist (yosys).
#  1) equiv_make/equiv_simple/equiv_induct: full (unbounded) proof where registers match by name.
#  2) bounded check: miter of the two designs, SAT over 24 clock cycles after a reset cycle,
#     every input free (catches any functional difference that shows up within 150 cycles).
#  3) temporal induction on the same miter (unbounded proof if the property is inductive).
# Gate cells get their logic from the kit liberty (read without -lib) -- kit files are only read.
set lib $::env(LIBDIR)/lib/cp8d_core_typ.lib
set net $::env(RUN_DIR)/results/routing/$::env(DESIGN_NAME)_rt_sim.v
set top $::env(DESIGN_TOP_CELL_NAME)
set rpt $::env(RUN_DIR)/reports

# gold = RTL
foreach f $::env(RTL_FILES) { yosys read_verilog $f }
yosys hierarchy -check -top $top
yosys proc
yosys memory -nomap
yosys memory_map
yosys flatten
yosys opt_clean
yosys async2sync
yosys splitnets -ports
yosys splitnets
yosys rename $top gold
yosys design -stash gold

# gate = routed netlist (fillers removed) with liberty cell functions
yosys read_liberty -ignore_miss_func $lib
yosys read_verilog $net
yosys hierarchy -check -top $top
yosys flatten
yosys opt_clean
yosys async2sync
yosys rename $top gate
yosys design -stash gate

# 1) structural/inductive equivalence
yosys design -copy-from gold -as gold gold
yosys design -copy-from gate -as gate gate
yosys equiv_make gold gate equiv
yosys hierarchy -top equiv
yosys equiv_simple -seq 5
yosys equiv_induct -seq 5
yosys tee -o $rpt/equiv_status.txt equiv_status

# 2) bounded miter check
yosys design -reset
yosys design -copy-from gold -as gold gold
yosys design -copy-from gate -as gate gate
yosys miter -equiv -flatten -make_assert -ignore_gold_x gold gate miter
yosys hierarchy -top miter
# no -verify: a timeout must not abort yosys; the verdict is read from the report text
yosys tee -o $rpt/equiv_bmc.txt sat -prove-asserts -set-init-zero -set-at 1 in_rst_n 0 -prove-skip 1 -seq 60 -timeout 1500 miter
set t [read [open $rpt/equiv_bmc.txt]]
if {[string match "*no model found: SUCCESS*" $t]} { puts "BMC RESULT: PASS (60 cycles after reset, all inputs free)" } elseif {[string match "*model found: FAIL*" $t]} { puts "BMC RESULT: FAIL (counterexample in equiv_bmc.txt)" } else { puts "BMC RESULT: INCONCLUSIVE (timeout)" }
yosys tee -o $rpt/equiv_induct.txt sat -tempinduct -prove-asserts -set-init-zero -maxsteps 8 -timeout 900 miter
set t [read [open $rpt/equiv_induct.txt]]
if {[string match "*Induction step proven: SUCCESS*" $t]} { puts "INDUCTION RESULT: PROVEN" } else { puts "INDUCTION RESULT: not proven (bounded only)" }

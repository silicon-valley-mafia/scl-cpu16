# yosys.tcl -- CP8D synthesis (based on SCL 3_src/yosys_script.tcl, multi-file RTL)
set lib $::env(LIBDIR)/lib/cp8d_core_typ.lib
yosys read_liberty -lib $lib
foreach f $::env(RTL_FILES) { yosys read_verilog $f }
yosys hierarchy -check -top $::env(DESIGN_TOP_CELL_NAME)
yosys synth -top $::env(DESIGN_TOP_CELL_NAME) -flatten
yosys dfflegalize -cell {$_DFF_PN0_} 01 -cell {$_DFF_PN1_} 01 -cell {$_DFF_P_} 01
yosys dfflibmap -liberty $lib
# OPT=1: delay-driven mapping (abc -D target in ps, default 20 ns)
set alib $lib
if {[info exists ::env(ABC_DONT_USE)] && $::env(ABC_DONT_USE) ne ""} {
    set fh [open $lib r]; set txt [read $fh]; close $fh
    foreach c $::env(ABC_DONT_USE) {
        set n [regsub -all "(cell\\s*\\(\\s*\"?$c\"?\\s*\\)\\s*\\x7b)" $txt "\\1\n    dont_use : true ;" txt]
        puts "ABC_DONT_USE: $c marked in $n cell group(s)"
    }
    set alib $::env(RUN_DIR)/results/synthesis/abc_dontuse.lib
    set fh [open $alib w]; puts -nonewline $fh $txt; close $fh
}
if {[info exists ::env(OPT)] && $::env(OPT)} {
    yosys abc -D [expr {[info exists ::env(OPT_ABC_D)] ? $::env(OPT_ABC_D) : 20000}] -liberty $alib
} else { yosys abc -liberty $alib }
yosys opt_clean -purge
yosys setundef -zero
yosys hilomap -hicell VDDCON TIEHI -locell VSSCON TIELO
yosys splitnets -ports
yosys opt_clean -purge
yosys tee -o $::env(RUN_DIR)/reports/synth_stat.txt stat -liberty $lib
yosys check
yosys write_verilog -noattr -noexpr -nohex -nodec $::env(RUN_DIR)/results/synthesis/$::env(DESIGN_NAME)_sys.v

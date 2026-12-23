# common.tcl -- read CP8D tech/cell views (paths per SCL 3_src scripts)
read_lef $::env(TECHLEF)
read_lef $::env(LIBDIR)/lef/core_cp8d.lef
read_lef $::env(LIBDIR)/lef/pads_cp8d.lef
read_lef $::env(LIBDIR)/lef/corner_cp8d.lef
read_liberty $::env(LIBDIR)/lib/cp8d_core_typ.lib
set R $::env(RUN_DIR)/results
set N $::env(DESIGN_NAME)

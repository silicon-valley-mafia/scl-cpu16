#!/usr/bin/env python3
"""pack.py <out.zip> <run_dir> -- design/log files bundle for the eChipHub upload (procedure step 6, item 6).
Own design data only: RTL, testbench, constraints, flow scripts, netlists, DEF, reports, logs, pictures.
No PDK files (libs, LEFs, decks, pad GDS) are included."""
import sys, zipfile, glob, os
out, run = sys.argv[1], sys.argv[2]
pats = ["rtl/*.v", "tb/*.v", "flow/*.sdc", "flow/*.tcl", "flow/*.py", "flow/*.sh", "docs/*.md",
        run + "/results/synthesis/*.v", run + "/results/routing/*.v", run + "/results/routing/*.def",
        run + "/results/gds/*.cdl", run + "/results/chip/*.cdl",
        run + "/reports/*.rpt", run + "/reports/*.txt", run + "/logs/*.log", run + "/images/*.png"]
skip = ("io_pad_cp8d.cdl", "core_iolib_cp8d.cdl")
n = 0
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for p in pats:
        for f in sorted(glob.glob(p)):
            if os.path.basename(f) in skip: continue
            arc = os.path.relpath(f, run) if os.path.abspath(f).startswith(os.path.abspath(run)) else f
            z.write(f, os.path.join("design_files", arc)); n += 1
print("design files zip: %d files -> %s" % (n, out))

# gdscmp.py -- is a freshly built GDS the SAME layout as the submitted one? (md5 differs between runs only
# because a GDS records its write time). KLayout LayoutDiff: cells, instances, shapes, texts, layers.
# usage: klayout -b -r gdscmp.py -rd a=<new.gds> -rd b=<submitted.gds>
import pya, sys
la = pya.Layout(); la.read(a)
lb = pya.Layout(); lb.read(b)
same = pya.LayoutDiff().compare(la, lb, pya.LayoutDiff.Verbose)
print("GDSCMP %s : %s vs %s" % ("IDENTICAL LAYOUT" if same else "DIFFERENT", a.split("/")[-1], b))
sys.exit(0 if same else 3)

# maxwidth.py -- CP8D design rule 10.5.1 (SCL doc CSCB03002Y Annexure-1): metal1 / metal2 width max 25 um.
# SCL's cp8d_drc.drc does not implement it, so it is checked here. Only geometry this flow drew is checked
# (core block incl. its std cells, chip-level straps and sheets); SCL frame, pad, logo and silicon-number
# cells are skipped (their layout is SCL's own).
# usage: klayout -b -r maxwidth.py -rd gds= -rd top= -rd kit_gds=a.gds:b.gds -rd out=report.txt
import pya
LIM = 25.0
ly = pya.Layout(); ly.read(gds)
topc = ly.cell(top) if ly.cell(top) is not None else ly.top_cell()
kit, kit_top = set(), set()
for kg in kit_gds.split(":"):
    if not kg: continue
    kl = pya.Layout(); kl.read(kg)
    for ci in range(kl.cells()):
        c = kl.cell(ci)
        if c is not None: kit.add(c.name)
    for kt in kl.top_cells():
        if not any(True for _ in kt.each_inst()): continue
        for li in kl.layer_indexes():
            inf = kl.get_info(li)
            for s in kt.shapes(li).each(): kit_top.add((inf.layer, inf.datatype, s.to_s()))
kit.discard(topc.name)
for ci in range(ly.cells()):
    c = ly.cell(ci)
    if c is not None and c.name.endswith("_SILNO"): kit.add(c.name)
dbu = ly.dbu
h = int(round(LIM / 2 / dbu))
lines = ["MAX METAL WIDTH CHECK (CP8D rule 10.5.1, limit %.1f um) -- %s top %s" % (LIM, gds.split("/")[-1], topc.name),
         "skipped SCL cells: %d names; skipped SCL frame top-level shapes: %d" % (len(kit), len(kit_top))]
total = 0
for L, name in ((8, "metal1"), (10, "metal2")):
    lis = [li for li in ly.layer_indexes() if ly.get_info(li).layer == L and ly.get_info(li).datatype == 0]
    reg = pya.Region()
    for li in lis:
        it = topc.begin_shapes_rec(li)
        while not it.at_end():
            sh = it.shape()
            path = it.path()
            if path:
                skip = any(ly.cell(e.cell_inst().cell_index).name in kit for e in path)
            else:
                skip = (L, 0, sh.to_s()) in kit_top
            if not skip and (sh.is_box() or sh.is_polygon() or sh.is_path()):
                reg.insert(sh.polygon.transformed(it.trans()))
            it.next()
    reg.merge()
    wide = reg.sized(-h)
    parts = wide.sized(h) & reg
    lines.append("%s: own merged polygons %d, parts wider than %.1f um: %d" % (name, reg.count(), LIM, wide.count()))
    for p in wide.each():
        b = p.bbox().enlarged(h, h)
        lines.append("  wide part bbox (%.2f,%.2f)-(%.2f,%.2f) um, min dimension %.2f um" %
                     (b.left * dbu, b.bottom * dbu, b.right * dbu, b.top * dbu, min(b.width(), b.height()) * dbu))
    total += wide.count()
lines.append("MAXWIDTH_VIOLATIONS %d" % total)
open(out, "w").write("\n".join(lines) + "\n")
print("\n".join(lines))

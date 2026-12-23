# tapeout.py -- final tape-out GDS for the eChipHub/SCL portal (procedure doc 2026-12-21, section 3)
# klayout -b -r flow/tapeout.py -rd chip_gds= -rd sn= -rd out_gds= [-rd sn_gds=<block.gds>|dummy] [-rd sn_xy=x,y]
#  * top cell renamed to the silicon number (case kept exactly as issued, e.g. OS0012)
#  * the SCL silicon-number GDS block is inserted UNCHANGED (no scaling/rotation/flattening), translated only,
#    into a free area found automatically (nearest the OS_SCL logo) or at sn_xy; its own top cell is renamed
#    <sn>_SILNO only if it clashes with the chip top-cell name
#  * checks: bbox exactly (0,0)-(die_um,die_um) (-rd die_um=3000|4000, default 3000), every coordinate on the 0.005 um grid
import pya, sys, math

g = globals()
chip_gds, sn, out_gds = g["chip_gds"], g["sn"], g["out_gds"]
sn_gds = g.get("sn_gds", "") or ""
sn_xy = g.get("sn_xy", "") or ""
MARGIN = 10.0          # um clearance from every existing shape
EDGE = 20.0            # um clearance from the die edge
log = []
def die_msg(m):
    print("\n".join(log)); print("TAPEOUT ERROR: " + m); sys.exit(3)

ly = pya.Layout(); ly.read(chip_gds)
top = ly.top_cell()
log.append("chip input %s top %s dbu %g" % (chip_gds, top.name, ly.dbu))
top.name = sn
log.append("top cell renamed -> %s" % sn)
DIE_UM = float(g.get("die_um", "3000") or 3000)
die = pya.Box(0, 0, int(round(DIE_UM / ly.dbu)), int(round(DIE_UM / ly.dbu)))

# ------------------------------------------------------------- silicon-number block
blk = None
if sn_gds == "dummy":          # flow test only: 120 x 40 um metal1 comb, never submitted
    blk = ly.create_cell("SN_DUMMY_TEST")
    m1 = ly.layer(8, 0)
    for i in range(15):
        blk.shapes(m1).insert(pya.DBox(i * 8.0, 0, i * 8.0 + 4.0, 40.0))
    log.append("block: DUMMY test comb (not for submission)")
elif sn_gds:
    bl = pya.Layout(); bl.read(sn_gds)
    if abs(bl.dbu - ly.dbu) > 1e-12:
        log.append("WARNING block dbu %g != chip dbu %g (KLayout converts exactly on copy)" % (bl.dbu, ly.dbu))
    btop = bl.top_cell()
    name = btop.name if ly.cell(btop.name) is None and btop.name != sn else sn + "_SILNO"
    blk = ly.create_cell(name)
    blk.copy_tree(btop)
    SCL_BLOCK_CELLS = {name} | {ly.cell(ci).name for ci in blk.called_cells()}
    log.append("block: %s top cell %s -> inserted as cell %s (geometry unchanged)" % (sn_gds, btop.name, name))

if blk is not None:
    bb = blk.bbox()
    if bb.empty(): die_msg("silicon-number block is empty")
    log.append("block bbox %.3f x %.3f um" % (bb.width() * ly.dbu, bb.height() * ly.dbu))
    # occupied area: every drawn shape of the chip on every layer, except outline-type layers
    occ = pya.Region()
    for li in ly.layer_indexes():
        r = pya.Region(top.begin_shapes_rec(li))
        if r.is_empty(): continue
        big = max((p.area() for p in r.each()), default=0)   # true polygon area (a ring's bbox is the whole die)
        if big > 0.25 * die.area():
            log.append("layer %s ignored for placement (outline-type, one shape covers >25%% of the die)" % ly.get_info(li))
            continue
        occ += r
    occ.merge()
    m = int(round(MARGIN / ly.dbu)); e = int(round(EDGE / ly.dbu))
    if sn_xy:
        x, y = [float(v) for v in sn_xy.split(",")]
        org = pya.Point(int(round(x / ly.dbu)), int(round(y / ly.dbu)))
        log.append("block origin given: %s" % sn_xy)
    else:
        free = pya.Region(die.enlarged(-e, -e)) - occ.sized(m)
        hw, hh = (bb.width() + 1) // 2 + int(1 / ly.dbu), (bb.height() + 1) // 2 + int(1 / ly.dbu)
        cand = free.sized(-hw, -hh)
        logo = [i for i in top.each_inst() if i.cell.name.startswith("OS_SCL_logo")]
        target = logo[0].bbox().center() if logo else pya.Point(0, 0)
        um = int(round(1 / ly.dbu))
        if not cand.is_empty():
            best = min((pt for p in cand.each() for pt in p.each_point_hull()), key=lambda q: q.sq_distance(target))
            # block origin so that its bbox centre sits on 'best', snapped to a whole micron
            cx = best.x - (bb.left + bb.width() // 2); cy = best.y - (bb.bottom + bb.height() // 2)
            org = pya.Point(int(round(cx / um)) * um, int(round(cy / um)) * um)
            how = "region search"
        else:
            # raster fallback (2 um pixels): the region erosion above misses real pockets for large blocks
            # (seen with the 270 x 60 um OS0012 block). Every blocked pixel is conservative (bbox of each
            # trapezoid of occ sized by MARGIN), and the exact clash check below still validates the result.
            px = 2 * um
            nx, ny = die.width() // px, die.height() // px
            occmap = [bytearray(nx) for _ in range(ny)]
            ep = -(-e // px)
            for y in range(ny):
                if y < ep or y >= ny - ep: occmap[y][:] = b"\x01" * nx
                else: occmap[y][:ep] = b"\x01" * ep; occmap[y][nx - ep:] = b"\x01" * ep
            for poly in occ.sized(m).each():
                parts = [poly.bbox()] if poly.is_box() else [t.bbox() for t in poly.decompose_trapezoids()]
                for b in parts:
                    x0 = max(0, b.left // px); x1 = min(nx, -(-b.right // px))
                    y0 = max(0, b.bottom // px); y1 = min(ny, -(-b.top // px))
                    if x1 <= x0 or y1 <= y0: continue
                    one = b"\x01" * (x1 - x0)
                    for y in range(y0, y1): occmap[y][x0:x1] = one
            S = [[0] * (nx + 1)]
            for y in range(ny):
                row, prev, cur, acc = occmap[y], S[-1], [0] * (nx + 1), 0
                for x in range(nx):
                    acc += row[x]; cur[x + 1] = prev[x + 1] + acc
                S.append(cur)
            w = -(-bb.width() // px) + 1; h = -(-bb.height() // px) + 1
            tx, ty = target.x / px, target.y / px
            bestd, best = None, None
            for y in range(0, ny - h + 1):
                a, c = S[y], S[y + h]
                for x in range(0, nx - w + 1):
                    if c[x + w] - c[x] - a[x + w] + a[x] == 0:
                        d = (x + w / 2 - tx) ** 2 + (y + h / 2 - ty) ** 2
                        if bestd is None or d < bestd: bestd, best = d, (x, y)
            if best is None: die_msg("no free area large enough for the silicon-number block (region + raster search)")
            org = pya.Point(best[0] * px + px - bb.left, best[1] * px + px - bb.bottom)
            how = "raster search, 2 um pixels"
        log.append("block placed next to %s (%s)" % ("the OS_SCL logo" if logo else "(0,0)", how))
    top.insert(pya.CellInstArray(blk.cell_index(), pya.Trans(org)))
    placed = bb.moved(org.x, org.y)
    clash = occ.interacting(pya.Region(placed.enlarged(int(round(5 / ly.dbu)))))
    log.append("SILICON_NO_BLOCK origin X=%.3f Y=%.3f um, bbox (%.3f,%.3f)-(%.3f,%.3f) um, clearance-5um clash shapes %d" %
               (org.x * ly.dbu, org.y * ly.dbu, placed.left * ly.dbu, placed.bottom * ly.dbu,
                placed.right * ly.dbu, placed.top * ly.dbu, clash.count()))
    print("SNBOX %.0f,%.0f,%.0f,%.0f" % (placed.left * ly.dbu - 60, placed.bottom * ly.dbu - 60,
                                       placed.right * ly.dbu + 60, placed.top * ly.dbu + 60))
    if clash.count(): die_msg("block overlaps existing layout")
else:
    log.append("block: none inserted (silicon number not yet issued) -- NOT FINAL")

# ------------------------------------------------------------- checks
tb = top.bbox()
log.append("final bbox (%.3f,%.3f)-(%.3f,%.3f) um" % (tb.left * ly.dbu, tb.bottom * ly.dbu, tb.right * ly.dbu, tb.top * ly.dbu))
bbox_ok = tb == die
grid = int(round(0.005 / ly.dbu))
# geometry supplied by SCL (pad-frame top-level rings/labels, pad and logo cells) is kept byte-for-byte as
# delivered in the kit; it is checked and reported separately from the geometry this flow created
kit_cells, kit_top = set(), set()
for kg in (g.get("kit_gds", "") or "").split(":"):
    if not kg: continue
    kl = pya.Layout(); kl.read(kg)
    for ci in range(kl.cells()): kit_cells.add(kl.cell(ci).name)
    for kt in kl.top_cells():
        if not any(True for _ in kt.each_inst()): continue      # only a frame-type top (has instances)
        for li in kl.layer_indexes():
            inf = kl.get_info(li)
            for s in kt.shapes(li).each(): kit_top.add((inf.layer, inf.datatype, s.to_s()))
kit_cells |= globals().get("SCL_BLOCK_CELLS", set())     # SCL's silicon-number block is also SCL-supplied
kit_cells.discard(sn)
off_kit = 0
off = 0; tot = 0; per_cell = {}
for ci in range(ly.cells()):
    c = ly.cell(ci); off0 = off; ex = None
    in_kit_cell = c.name in kit_cells
    for li in ly.layer_indexes():
        inf = ly.get_info(li)
        for s in c.shapes(li).each():
            is_kit = in_kit_cell or (c.name == sn and (inf.layer, inf.datatype, s.to_s()) in kit_top)
            if s.is_text():
                pts = [s.text_pos]
            elif s.is_box():
                b = s.box; pts = [b.p1, b.p2]
            elif s.is_path():
                pts = list(s.path.each_point())
            else:
                pts = []
                if s.is_polygon() or s.is_simple_polygon():
                    pg = s.polygon; pts = list(pg.each_point_hull())
                    for h in range(pg.holes()): pts += list(pg.each_point_hole(h))
            for p in pts:
                tot += 1
                if p.x % grid or p.y % grid:
                    off += 1; off_kit += is_kit; ex = ex or "%s %s (%.4f,%.4f)" % (ly.get_info(li), s.to_s()[:30], p.x * ly.dbu, p.y * ly.dbu)
    for inst in c.each_inst():
        d = inst.trans.disp if not inst.is_complex() else inst.cplx_trans.disp
        tot += 1
        if int(round(d.x)) % grid or int(round(d.y)) % grid:
            off += 1; off_kit += in_kit_cell; ex = ex or "instance of %s at (%.4f,%.4f)" % (inst.cell.name, d.x * ly.dbu, d.y * ly.dbu)
    if off > off0: per_cell[c.name] = (off - off0, ex, "SCL kit cell" if in_kit_cell else ("top: SCL frame shapes + own" if c.name == sn else "own"))
for name, (n, ex, who) in sorted(per_cell.items(), key=lambda kv: -kv[1][0])[:25]:
    log.append("  off-grid in cell %-16s %-28s %5d   e.g. %s" % (name, "(" + who + ")", n, ex))
own = off - off_kit
log.append("grid check (0.005 um): %d of %d coordinates checked are off-grid" % (off, tot))
log.append("  in SCL-supplied geometry, kept unmodified (pad cells, logo, frame rings): %d" % off_kit)
log.append("  in geometry created by this design flow (core, straps, block placement): %d" % own)
log.append("BBOX_OK %s OWN_GRID_OK %s KIT_GRID_OK %s" % (bbox_ok, own == 0, off_kit == 0))
ly.write(out_gds)
log.append("wrote %s" % out_gds)
print("\n".join(log))
if not bbox_ok or own: sys.exit(3)

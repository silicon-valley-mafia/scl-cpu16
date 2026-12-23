# chip.py -- assemble the chip: SCL frame (3, 4 or 5 mm, -rd frame_mm=) + digital pad swaps + core block + straps
# klayout -b -r flow/chip.py -rd frame_gds= -rd pad_gds= -rd pad_lef= -rd pad_cdl= -rd core_gds= -rd core_def=
#         -rd core_cdl= -rd out_gds= -rd out_cdl= -rd top= -rd ox= -rd oy=
# Library pad cells are instanced unmodified from io_pad_cp8d.gds; only the frame's top level is rebuilt.
import pya, re, os, sys, math

V = {k: globals()[k] for k in ("frame_gds", "pad_gds", "pad_lef", "pad_cdl", "core_gds", "core_def",
                                "core_cdl", "out_gds", "out_cdl", "top", "ox", "oy")}
OX, OY = float(V["ox"]), float(V["oy"])
FMM = int(globals().get("frame_mm", "3") or 3)        # 3 = frame3mmx3mm (PWM chip), 4 = frame4mmx4mm
M1, VIA, M2 = (8, 0), (9, 0), (10, 0)
M1T, M2T = (8, 7), (10, 7)

# ---------------------------------------------------------------- slot map
# 3 mm: measured table (kept verbatim, it is what the PWM chip taped out with).
# 4 mm: built from the frame's own instances (signal pads only; PV* = power), numbered counter-clockwise from
#       the bottom-left exactly like the 3 mm table: bottom x asc, right y asc, top x desc, left y desc.
SLOT3 = {(350.95, 304.9): 1, (700.95, 304.9): 2, (1050.95, 304.9): 3, (1400.95, 304.9): 4,
        (1750.95, 304.9): 5, (2100.95, 304.9): 6, (2450.95, 304.9): 7,
        (2695.1, 350.95): 8, (2695.1, 700.95): 9, (2695.1, 1400.95): 10, (2695.1, 2305.8): 11, (2695.1, 2655.8): 12,
        (2450.95, 2695.1): 13, (2100.95, 2695.1): 14, (1750.95, 2695.1): 15, (1400.95, 2695.1): 16,
        (1050.95, 2695.1): 17, (700.95, 2695.1): 18, (350.95, 2695.1): 19,
        (304.9, 2655.8): 20, (304.9, 2305.8): 21, (304.9, 1400.95): 22, (304.9, 700.95): 23, (304.9, 350.95): 24}
# PAD -> (cell, {pad pin: core net}); core net names are the core block's port names
SWAP3 = {1: ("IPSH00", {"OUT1": "clk"}), 2: ("IPSH00", {"OUT1": "rst_n"}), 3: ("IPSH00", {"OUT1": "spi_miso"}),
        4: ("BPT101", {"CORE1": "gio_in", "IO": "gio_oen", "CORE": "gio_oen"}),
        5: ("IPSH00", {"OUT1": "boot_hold"}), 6: ("IPSH00", {"OUT1": "gpi0"}),
        19: ("OTPD02", {"IN1": "spi_sck"}), 18: ("OTPD02", {"IN1": "spi_cs_n"}), 17: ("OTPD02", {"IN1": "spi_mosi"}),
        16: ("OTPD02", {"IN1": "halted"}), 15: ("OTPD02", {"IN1": "gpo"}), 14: ("IPSH00", {"OUT1": "gpi1"})}
# 4 mm: bottom slots 1..8 at x 350.95 700.95 1050.95 1750.95 2100.95 2800.95 3150.95 3500.95,
#       top slots 17..24 at x 3500.95 ... 350.95 (24 = x 350.95)
SWAP4 = {1: ("IPSH00", {"OUT1": "clk"}), 2: ("IPSH00", {"OUT1": "rst_n"}), 3: ("IPSH00", {"OUT1": "spi_miso"}),
        4: ("BPT101", {"CORE1": "gio_in", "IO": "gio_oen", "CORE": "gio_oen"}),
        5: ("IPSH00", {"OUT1": "boot_hold"}), 6: ("IPSH00", {"OUT1": "gpi0"}),
        24: ("OTPD02", {"IN1": "spi_sck"}), 23: ("OTPD02", {"IN1": "spi_cs_n"}), 22: ("OTPD02", {"IN1": "spi_mosi"}),
        21: ("OTPD02", {"IN1": "halted"}), 20: ("OTPD02", {"IN1": "gpo"}), 19: ("IPSH00", {"OUT1": "gpi1"})}
# 5 mm (frame5mmx5mm, measured): 11 signal slots per edge -> bottom 1..11 at x 350.95 700.95 1050.95 1400.95 2100.95
#       2450.95 ...; top 23..33 at x 4550.95 ... 350.95 (33 = x 350.95, 28 = x 2450.95); 44 signal slots
SWAP5 = {1: ("IPSH00", {"OUT1": "clk"}), 2: ("IPSH00", {"OUT1": "rst_n"}), 3: ("IPSH00", {"OUT1": "spi_miso"}),
        4: ("BPT101", {"CORE1": "gio_in", "IO": "gio_oen", "CORE": "gio_oen"}),
        5: ("IPSH00", {"OUT1": "boot_hold"}), 6: ("IPSH00", {"OUT1": "gpi0"}),
        33: ("OTPD02", {"IN1": "spi_sck"}), 32: ("OTPD02", {"IN1": "spi_cs_n"}), 31: ("OTPD02", {"IN1": "spi_mosi"}),
        30: ("OTPD02", {"IN1": "halted"}), 29: ("OTPD02", {"IN1": "gpo"}), 28: ("IPSH00", {"OUT1": "gpi1"})}
SWAP = {3: SWAP3, 4: SWAP4, 5: SWAP5}[FMM]
edge_lo, edge_hi = 304.9, FMM * 1000 - 304.9

def key(t):
    return (round(t.disp.x, 2), round(t.disp.y, 2))

# ---------------------------------------------------------------- LEF pad pins (core-side stubs at y=0)
lef = open(V["pad_lef"]).read()
def lef_pin_rects(cell, pin, layer="metal2"):
    m = re.search(r"MACRO %s\b(.*?)END %s\b" % (cell, cell), lef, re.S)
    p = re.search(r"\n  PIN %s\b(.*?)\n  END %s\b" % (re.escape(pin), re.escape(pin)), m.group(1), re.S)
    out, lay = [], None
    for l, r in re.findall(r"LAYER (\S+) ;|RECT ([^;]*);", p.group(1)):
        if l: lay = l; continue
        x0, y0, x1, y1 = map(float, r.split())
        if lay == layer: out.append(pya.DBox(x0, y0, x1, y1))
    return out
def stub(cell, pin, layer="metal2"):
    rs = [r for r in lef_pin_rects(cell, pin, layer) if r.bottom == 0.0]
    if not rs: raise SystemExit("no y=0 stub for %s.%s" % (cell, pin))
    return max(rs, key=lambda r: r.height())

# ---------------------------------------------------------------- core DEF: pins + rings
d = open(V["core_def"]).read()
dbu = float(re.search(r"UNITS DISTANCE MICRONS (\d+)", d).group(1))
die = list(map(float, re.search(r"DIEAREA \( (\S+) (\S+) \) \( (\S+) (\S+) \)", d).groups()))
pins = {}
psec = re.search(r"\nPINS \d+ ;(.*?)\nEND PINS", d, re.S).group(1)
for blk in psec.split("\n    - ")[1:]:
    name = blk.split()[0]
    m = re.search(r"LAYER (\S+) \( (\S+) (\S+) \) \( (\S+) (\S+) \)", blk)
    pl = re.search(r"(PLACED|FIXED) \( (\S+) (\S+) \) (\S+)", blk)
    if not (m and pl): continue
    x0, y0, x1, y1 = [float(v) / dbu for v in m.groups()[1:]]
    px, py, o = float(pl.group(2)) / dbu, float(pl.group(3)) / dbu, pl.group(4)
    if o in ("S", "FS"): x0, y0, x1, y1 = -x1, -y1, -x0, -y0
    elif o in ("E", "FE"): x0, y0, x1, y1 = -y1, x0, -y0, x1
    elif o in ("W", "FW"): x0, y0, x1, y1 = y0, -x1, y1, -x0
    pins[name.replace("\\", "")] = pya.DBox(px + x0 + OX, py + y0 + OY, px + x1 + OX, py + y1 + OY)
rings = {"VDD": [], "GROUND": []}
for net in rings:
    m = re.search(r"\n    - %s .*?;" % net, re.search(r"\nSPECIALNETS.*?END SPECIALNETS", d, re.S).group(0), re.S)
    for lay, w, a, b, c, e in re.findall(r"(metal\d) (\d+) \+ SHAPE RING \( (\S+) (\S+) \) \( (\S+) (\S+) \)", m.group(0)):
        w = float(w) / dbu; a, b, c, e = [float(v) / dbu for v in (a, b, c, e)]
        if a == c: box = pya.DBox(a - w / 2, min(b, e) - w / 2, a + w / 2, max(b, e) + w / 2)
        else:      box = pya.DBox(min(a, c) - w / 2, b - w / 2, max(a, c) + w / 2, b + w / 2)
        rings[net].append((lay, box.moved(OX, OY)))
def ring(net, lay, side):
    rs = [b for l, b in rings[net] if l == lay]
    f = {"bottom": lambda b: b.center().y, "top": lambda b: -b.center().y,
         "left": lambda b: b.center().x, "right": lambda b: -b.center().x}[side]
    return min(rs, key=f)

# ---------------------------------------------------------------- build the chip layout
ly = pya.Layout(); ly.read(V["pad_gds"])                  # all library pad cells, pristine
ly.dbu = 0.001
fr = pya.Layout(); fr.read(V["frame_gds"])
ftop = fr.top_cell()
if FMM == 3:
    SLOT = SLOT3
else:
    sig = [key(inst.dcplx_trans) for inst in ftop.each_inst()
           if not inst.cell.name.startswith(("PV", "OS_SCL_logo", "CORNER"))]
    near = lambda a, b: abs(a - b) < 0.05
    order = (sorted([k for k in sig if near(k[1], edge_lo)], key=lambda k: k[0]) +
             sorted([k for k in sig if near(k[0], edge_hi)], key=lambda k: k[1]) +
             sorted([k for k in sig if near(k[1], edge_hi)], key=lambda k: -k[0]) +
             sorted([k for k in sig if near(k[0], edge_lo)], key=lambda k: -k[1]))
    if len(order) != len(sig): raise SystemExit("frame: %d signal pads, %d on an edge" % (len(sig), len(order)))
    SLOT = {k: n + 1 for n, k in enumerate(order)}
NSLOT = len(SLOT)
print("slot map (%d mm, %d signal slots): %s" % (FMM, NSLOT, " ".join("%d@%.2f,%.2f" % (v, k[0], k[1]) for k, v in sorted(SLOT.items(), key=lambda kv: kv[1]))))
for p in SWAP:
    if p not in SLOT.values(): raise SystemExit("SWAP pad %d not in the slot map" % p)
core = pya.Layout(); core.read(V["core_gds"])
ctop = core.top_cell()
top = ly.create_cell(V["top"])
L = {k: ly.layer(*k) for k in (M1, VIA, M2, M1T, M2T)}

slot_inst = {}
for inst in ftop.each_inst():
    cn = inst.cell.name
    t = inst.dcplx_trans
    if cn.startswith("OS_SCL_logo"):
        logo = ly.create_cell(cn); logo.copy_tree(inst.cell)
        top.insert(pya.DCellInstArray(logo.cell_index(), t)); continue
    k = key(t)
    pad = SLOT.get(k)
    cell = SWAP[pad][0] if pad in SWAP else cn
    lc = ly.cell(cell)
    if lc is None: raise SystemExit("pad cell %s missing from io_pad_cp8d.gds" % cell)
    top.insert(pya.DCellInstArray(lc.cell_index(), t))
    slot_inst[pad if pad else (cn, k)] = (cell, t)

# frame top-level shapes (metal1 VDD/GROUND rings, labels); drop PADn_OUT labels of swapped pads
for li in fr.layer_indexes():
    info = fr.get_info(li)
    tl = ly.layer(info.layer, info.datatype)
    for s in ftop.shapes(li).each():
        if s.is_text():
            m = re.match(r"PAD(\d+)_OUT$", s.text_string)
            if m and int(m.group(1)) in SWAP: continue
        top.shapes(tl).insert(s)

# core block (std cells keep their names)
cc = ly.create_cell(ctop.name); cc.copy_tree(ctop)
top.insert(pya.DCellInstArray(cc.cell_index(), pya.DTrans(OX, OY)))

def add(layer, box):   # snapped outward to the 0.005 um tape-out grid
    s = lambda v, f: f(round(v / 0.005, 6)) * 0.005
    top.shapes(L[layer]).insert(pya.DBox(s(box.left, math.floor), s(box.bottom, math.floor),
                                         s(box.right, math.ceil), s(box.top, math.ceil)))
def vias(box):     # via array, 1.5 squares on a 3.0 pitch, >=0.5 enclosure
    nx = int((box.width() - 1.0) // 3.0); ny = int((box.height() - 1.0) // 3.0)
    x0 = box.left + (box.width() - (nx - 1) * 3.0 - 1.5) / 2; y0 = box.bottom + (box.height() - (ny - 1) * 3.0 - 1.5) / 2
    for i in range(nx):
        for j in range(ny):
            add(VIA, pya.DBox(x0 + 3 * i, y0 + 3 * j, x0 + 3 * i + 1.5, y0 + 3 * j + 1.5))
    return nx * ny

log = []
# ---------------------------------------------------------------- signal straps (metal2, frame edge -> core pin)
for pad, (cell, pm) in SWAP.items():
    t = slot_inst[pad][1]
    for ppin, net in pm.items():
        s = t * stub(cell, ppin)
        c = pins[net]
        bottom = s.top <= edge_lo + 0.01
        if bottom:
            add(M2, pya.DBox(s.left, edge_lo - 3, s.right, edge_lo))
            add(M2, pya.DBox(min(s.left, c.left), edge_lo, max(s.right, c.right), c.bottom + 3))
        else:
            add(M2, pya.DBox(s.left, edge_hi, s.right, edge_hi + 3))
            add(M2, pya.DBox(min(s.left, c.left), c.top - 3, max(s.right, c.right), edge_hi))
        log.append("strap PAD%-2d %-6s.%-5s -> %-12s pad x %.2f..%.2f core x %.2f..%.2f" %
                   (pad, cell, ppin, net, s.left, s.right, c.left, c.right))

# ---------------------------------------------------------------- VDD: metal1 sheets frame inner ring -> core VDD ring (top/bottom)
for side in ("bottom", "top"):
    vr = ring("VDD", "metal1", side); gr = ring("GROUND", "metal1", side)
    if side == "bottom": b = pya.DBox(vr.left, edge_lo - 3, vr.right, min(vr.top, gr.bottom - 6))
    else:                b = pya.DBox(vr.left, max(vr.bottom, gr.top + 6), vr.right, edge_hi + 3)
    # CP8D rule 10.5.1 (max metal width 25 um, not in SCL's deck): a comb of 20 um fingers, 4 um gaps, never one wide sheet
    keep_out = [t * ly.cell(cl).dbbox() for (cn, k), (cl, t) in [(kk, vv) for kk, vv in slot_inst.items() if isinstance(kk, tuple)]
                if cn.startswith("PV") and abs(k[1] - (edge_lo if side == "bottom" else edge_hi)) < 0.05]
    x = b.left; nf = 0; ns = 0
    while x < b.right - 0.01:
        f = pya.DBox(x, b.bottom, min(x + 20.0, b.right), b.top)
        if any(f.left < kb.right + 5 and f.right > kb.left - 5 for kb in keep_out): ns += 1
        else: add(M1, f); nf += 1
        x += 24.0
    log.append("VDD metal1 %s %s as %d fingers (%d skipped at %d power pads)" % (side, b, nf, ns, len(keep_out)))

# ---------------------------------------------------------------- GROUND: PVSS01 metal2 tab -> metal1 under the VDD ring -> GND ring
cm1 = pya.Region(core.top_cell().begin_shapes_rec(core.layer(*M1))).transformed(pya.Trans(int(OX * 1000), int(OY * 1000)))
cm1.merge()
tab = stub("PVSS01", "GROUND")
for (cn, k), (cell, t) in [(kk, vv) for kk, vv in slot_inst.items() if isinstance(kk, tuple) and kk[0] == "PVSS01"]:
    if not (abs(k[0] - edge_lo) < 0.05 or abs(k[0] - edge_hi) < 0.05):
        log.append("GND: PVSS01 at %.2f,%.2f on the top/bottom edge, joined by the frame ground ring (no strap)" % k); continue
    tb = t * tab
    left = abs(k[0] - edge_lo) < 0.05
    vr = ring("VDD", "metal2", "left" if left else "right"); gr = ring("GROUND", "metal2", "left" if left else "right")
    if left:  x1, x2 = edge_lo + 5, gr.right - 3     # metal1 span (clear of the frame VDD ring by 5 um)
    else:     x1, x2 = gr.left + 3, edge_hi - 5
    clr = 3.0
    win = pya.DBox(x1 - clr, tb.bottom + 2, x2 + clr, tb.top - 2)
    occ = cm1 & pya.Region(win.to_itype(0.001))
    ys = [(tb.bottom + 2, tb.top - 2)]
    for p in occ.each():
        bb = p.bbox().to_dtype(0.001); lo, hi = bb.bottom - clr, bb.top + clr
        ys = [seg for a, bb2 in ys for seg in ((a, min(bb2, lo)), (max(a, hi), bb2)) if seg[1] - seg[0] > 0.01]
    a, b2 = max(ys, key=lambda s: s[1] - s[0])
    h = min(b2 - a, 20.0)
    if h < 6.0: raise SystemExit("no free metal1 band for GROUND strap near PVSS at %s: %s" % (tb, ys))
    yc = (a + b2) / 2; y0, y1 = yc - h / 2, yc + h / 2
    m1 = pya.DBox(x1, y0, x2, y1); add(M1, m1)
    if left:
        m2 = pya.DBox(edge_lo - 3, y0, vr.left - 3, y1); add(M2, m2)
        n1 = vias(pya.DBox(x1, y0, vr.left - 3, y1)); n2 = vias(pya.DBox(gr.left, y0, x2, y1))
    else:
        m2 = pya.DBox(vr.right + 3, y0, edge_hi + 3, y1); add(M2, m2)
        n1 = vias(pya.DBox(vr.right + 3, y0, x2, y1)); n2 = vias(pya.DBox(x1, y0, gr.right, y1))
    log.append("GND %s: band y %.2f..%.2f m1 %s m2 %s vias %d+%d" % ("left" if left else "right", y0, y1, m1, m2, n1, n2))

# keep only cells reachable from the chip top (drop unused library pads/cores)
keep = set([top.cell_index()]); keep.update(top.called_cells())
ly.delete_cells([c.cell_index() for c in ly.each_cell() if c.cell_index() not in keep])
bb = top.dbbox()
log.append("chip bbox %s top %s cells %d" % (bb, top.name, len(keep)))
ly.write(V["out_gds"])

# ---------------------------------------------------------------- chip CDL
pc = open(V["pad_cdl"]).read()
ports = {m.group(1): m.group(2).split() for m in re.finditer(r"^\.subckt (\S+) ([^\n]*)", pc, re.M | re.I)}
cl = open(V["core_cdl"]).read().replace("\n+", " ")
m = re.search(r"^\.subckt (\S+) ([^\n]*)", cl, re.M | re.I)
cname, cports_raw = m.group(1), m.group(2).split()
# verilog2spice lists GROUND VDD twice (first and last); a subcircuit must not repeat a pin
cports = []
for p in cports_raw:
    if p not in cports: cports.append(p)
core_cdl_chip = os.path.join(os.path.dirname(V["out_cdl"]), cname.lower() + "_chip.cdl")
with open(core_cdl_chip, "w") as f:
    f.write(cl[:m.start()] + ".SUBCKT %s %s" % (cname, " ".join(cports)) + cl[m.end():])
# one spelling for every net: no SPICE escape, lower case, bus bit [n] -> _n
def nn(n): return re.sub(r"[\[\]<>]", "_", n.replace("\\", "")).rstrip("_").lower()
toplist = ["PAD%d" % i for i in range(1, NSLOT + 1)]
kept_out = []
lines, i = [], 0
for pad in range(1, NSLOT + 1):
    cell, t = slot_inst[pad]
    i += 1
    nets = []
    for p in ports[cell]:
        if p in ("GROUND", "VDD"): nets.append(p)
        elif p in ("PAD", "PADIN"): nets.append("PAD%d" % pad)
        elif pad in SWAP and p in SWAP[pad][1]: nets.append(nn(SWAP[pad][1][p]))
        elif p == "OUT1": nets.append("PAD%d_OUT" % pad); kept_out.append("PAD%d_OUT" % pad)
        else: nets.append("PAD%d_%s" % (pad, p))
    lines.append("x%d %s %s" % (i, " ".join(nets), cell))
for (cn, k), (cell, t) in sorted([(kk, vv) for kk, vv in slot_inst.items() if isinstance(kk, tuple)]):
    i += 1
    lines.append("x%d %s %s" % (i, " ".join(p if p in ("VDD", "GROUND") else "%s_%d" % (p, i) for p in ports[cell]), cell))
lines.append("xcore %s %s" % (" ".join(p if p in ("VDD", "GROUND") else nn(p) for p in cports), cname))
with open(V["out_cdl"], "w") as f:
    f.write("* %s -- %d mm CP8D chip: frame%dmmx%dmm (pads swapped per flow/chip.py) + %s\n" % (V["top"], FMM, FMM, FMM, cname))
    f.write(".SUBCKT %s %s %s VDD GROUND\n" % (V["top"], " ".join(toplist), " ".join(kept_out)))
    f.write("\n".join(lines) + "\n.ENDS %s\n\n" % V["top"])
    f.write(".include %s\n.include %s\n" % (os.path.basename(core_cdl_chip), os.path.basename(V["pad_cdl"])))
log.append("cdl: %d pad instances + core, ports %d" % (i, len(toplist) + len(kept_out) + 2))
print("\n".join(log))

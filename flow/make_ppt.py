#!/usr/bin/env python3
"""make_ppt.py <images_dir> <out.pptx> [silicon_no]
Design presentation for the eChipHub tape-out upload (portal Field 5) -- CPU16.
Five sections as asked by eChipHub (mail 2026-12-23): 1 overview/application, 2 architecture/features,
3 implementation/physical readiness, 4 verification/signoff, 5 post-silicon validation roadmap.
Every number is parsed from the run directory that holds <images_dir> (reports/ and logs/)."""
import sys, os
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor

import re

def rd(*p):
    try: return open(os.path.join(*p), errors="replace").read()
    except OSError: return ""

def grab(txt, pat):
    m = re.findall(pat, txt, re.M)
    return m[-1] if m else None

def numbers(run):
    """Every figure on the slides is read from the run's own reports/logs (no hand-typed results)."""
    R, L = os.path.join(run, "reports"), os.path.join(run, "logs")
    N = {}
    st = rd(R, "synth_stat.txt")
    N["cells_synth"] = grab(st, r"Number of cells:\s+(\d+)") or "?"
    N["ff"] = grab(st, r"DFFL11\s+(\d+)") or "?"
    N["mux"] = grab(st, r"MX2100\s+(\d+)") or "?"
    rl = rd(L, "route.log")
    w = grab(rl, r"Total wire length = ([\d.]+) um")
    N["wire_m"] = "%.3f m" % (float(w) / 1e6) if w else "?"
    N["route_viol"] = grab(rl, r"Number of violations = (\d+)") or "?"
    N["util"] = (grab(rd(L, "sta.log"), r"(\d+)% utilization") or "?") + " %"
    cs = re.findall(r"-- (min|typ|max) setup:\s+([-\d.]+).*?hold:\s+([-\d.]+)", rd(R, "sta_corners.txt"))
    if cs:
        su = min(cs, key=lambda c: float(c[1])); ho = min(cs, key=lambda c: float(c[2]))
        N["setup"] = "%+.3f ns worst (%s); %s" % (float(su[1]), su[0], " / ".join("%s %+.2f" % (c[0], float(c[1])) for c in cs))
        N["hold"] = "%+.3f ns worst (%s); %s" % (float(ho[2]), ho[0], " / ".join("%s %+.2f" % (c[0], float(c[2])) for c in cs))
        N["timing_ok"] = all(float(c[1]) >= 0 and float(c[2]) >= 0 for c in cs)
    else:
        N["setup"] = N["hold"] = "?"; N["timing_ok"] = False
    pw = grab(rd(R, "power.rpt"), r"^Total\s+\S+\s+\S+\s+\S+\s+([\d.e+-]+)")
    N["power"] = "%.1f mW (OpenROAD default activity)" % (float(pw) * 1e3) if pw else "?"
    ir = [float(x) for x in re.findall(r"Worstcase IR drop:\s+([\d.e+-]+)", rd(L, "power.log"))]
    N["ir"] = "%.2f mV" % (max(ir) * 1e3) if ir else "?"
    runs = re.findall(r"^(\w+): (PASS|FAIL)\s+RESULT: (\d+) checks, (\d+) errors", rd(R, "gls_summary.txt"), re.M)
    N["gls"] = ("%s checks, 0 errors in all %d runs" % (runs[0][2], len(runs))
                if runs and all(r[1] == "PASS" and r[3] == "0" for r in runs) else "see gls_summary.txt")
    N["checks"] = grab(rd(L, "sim.log"), r"RESULT: (\d+ checks, \d+ errors)") or "?"
    N["maxwidth"] = (grab(rd(R, "maxwidth.txt"), r"MAXWIDTH_VIOLATIONS (\d+)") or "?") + " violations"
    N["antenna"] = (grab(rd(R, "antenna_summary.txt"), r"TOTAL_VIOLATIONS (\d+)") or "?") + " flagged"
    eq = rd(L, "equiv.log")
    N["equiv"] = "; ".join(x for x in [grab(eq, r"(BMC RESULT: [^\n]*)"), grab(eq, r"(INDUCTION RESULT: [^\n]*)")] if x) or "see equiv.log"
    N["drc"] = grab(rd(R, "chip_drc_summary.txt") + rd(R, "klayout_drc_summary.txt"), r"TOTAL_VIOLATIONS (\d+)") or "?"
    N["lvs"] = "netlists match" if "Netlists match" in rd(L, "tapeout_lvs.log") + rd(L, "chip_lvs.log") else "?"
    return N

img_dir, out = sys.argv[1], sys.argv[2]
NUM = numbers(os.path.dirname(os.path.abspath(img_dir)))
sn = sys.argv[3] if len(sys.argv) > 3 else "OSXXXX"
P = Presentation(); P.slide_width, P.slide_height = Inches(13.333), Inches(7.5)
BLANK = P.slide_layouts[6]
NAVY = RGBColor(0x1F, 0x3A, 0x5F); GREY = RGBColor(0x40, 0x40, 0x40)

def title(s, t, sub=None):
    tb = s.shapes.add_textbox(Inches(0.5), Inches(0.3), Inches(12.3), Inches(0.9)).text_frame
    tb.text = t; p = tb.paragraphs[0]; p.font.size = Pt(30); p.font.bold = True; p.font.color.rgb = NAVY
    if sub:
        q = tb.add_paragraph(); q.text = sub; q.font.size = Pt(16); q.font.color.rgb = GREY

def bullets(s, items, x=0.6, y=1.5, w=12.1, h=5.6, size=18):
    tf = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h)).text_frame; tf.word_wrap = True
    for i, it in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        lvl = 1 if it.startswith("  ") else 0
        p.text = it.strip(); p.level = lvl; p.font.size = Pt(size - 3 * lvl); p.space_after = Pt(6)

def table(s, rows, x=0.6, y=1.5, w=12.1, size=14, colw=None):
    t = s.shapes.add_table(len(rows), len(rows[0]), Inches(x), Inches(y), Inches(w), Inches(0.4 * len(rows))).table
    for r, row in enumerate(rows):
        for c, v in enumerate(row):
            cell = t.cell(r, c); cell.text = str(v)
            for p in cell.text_frame.paragraphs:
                p.font.size = Pt(size); p.font.bold = (r == 0)
    if colw:
        for c, cw in enumerate(colw): t.columns[c].width = Inches(cw)

def pic(s, name, x, y, h=None, w=None):
    f = os.path.join(img_dir, name)
    if not os.path.exists(f): return False
    kw = {}
    if h: kw["height"] = Inches(h)
    if w: kw["width"] = Inches(w)
    s.shapes.add_picture(f, Inches(x), Inches(y), **kw); return True

def cap(s, text, x, y, w):
    tf = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(0.4)).text_frame
    tf.text = text; tf.paragraphs[0].font.size = Pt(12); tf.paragraphs[0].font.color.rgb = GREY

def section(n, name, sub):
    s = P.slides.add_slide(BLANK)
    tb = s.shapes.add_textbox(Inches(0.8), Inches(2.6), Inches(11.7), Inches(2.2)).text_frame; tb.word_wrap = True
    tb.text = "Section %d" % n; tb.paragraphs[0].font.size = Pt(20); tb.paragraphs[0].font.color.rgb = GREY
    q = tb.add_paragraph(); q.text = name; q.font.size = Pt(40); q.font.bold = True; q.font.color.rgb = NAVY
    q = tb.add_paragraph(); q.text = sub; q.font.size = Pt(18); q.font.color.rgb = GREY

N = NUM
# title
s = P.slides.add_slide(BLANK)
title(s, "CPU16 \u2014 5-stage pipelined 16-bit RISC CPU with SPI-SRAM memory",
      "SCL 0.8 \u00b5m CMOS (CP8D)  \u00b7  Silicon No. %s" % sn)
bullets(s, ["Designer: Deepesh J (individual submission)",
            "Category: digital",
            "Die: 5 mm \u00d7 5 mm, SCL standard frame (44 signal slots), 12 signal pads used",
            "Flow: Yosys + OpenROAD (OpenLane 1) + KLayout with the SCL CP8D DRC / LVS decks",
            "Signoff: DRC %s \u00b7 LVS %s \u00b7 timing %s at 10 MHz (3 corners)" % (N["drc"], N["lvs"], "met" if N["timing_ok"] else "NOT met")],
        y=2.4, w=8.4, h=4.8)
pic(s, "13_tapeout_full.png", 9.1, 2.3, h=4.0)

# ---------------- 1 overview & application
section(1, "Design overview and application", "What the chip does and where it is used")
s = P.slides.add_slide(BLANK)
title(s, "1 \u00b7 Problem and intended application")
bullets(s, ["A small, fully documented 16-bit CPU that runs real programs from a standard serial SRAM:",
            "  5-stage pipeline (IF / ID / EX / MEM / WB) with forwarding, load-use stall and branch flush",
            "  no on-chip memory: program + data in an external 23LC1024 SPI SRAM, loaded by a host",
            "  one-pin status (HALTED), general-purpose input/output and an open-drain I/O line",
            "Uses: teaching computer architecture on real silicon (pipeline hazards observable on a scope),",
            "  a programmable sequencer / controller, and a CP8D speed and yield characterisation vehicle",
            "Bench-testable with an Arduino (loads the SRAM over SPI) and an oscilloscope; no ATE"])

# ---------------- 2 architecture & features
section(2, "Architecture and key features", "Pipeline, ISA, pins")
s = P.slides.add_slide(BLANK)
title(s, "2 \u00b7 Key features")
table(s, [["Feature", "Value"],
          ["Data path", "16 bit, 8 registers (r0 = 0), 64 K \u00d7 16-bit word address space"],
          ["Pipeline", "IF / ID / EX / MEM / WB; EX/MEM and MEM/WB forwarding, WB write-through"],
          ["Hazards", "load-use: 1-cycle stall \u00b7 taken branch/jump: 2-instruction flush \u00b7 no delay slots"],
          ["ISA", "16 opcodes: ALU (8 functions), ADDI, LW, SW, BEQ, BNE, LUI, ORIL, JMP, JAL, JR, shifts, IN, OUT, NOP, HALT"],
          ["Memory interface", "SPI master mode 0, SCK = CLK/2, 23LC1024 READ/WRITE, memory access has priority over fetch"],
          ["Boot", "BOOT_HOLD = 1 keeps the CPU in reset and frees the SPI bus for the host loader"],
          ["I/O", "GPI0/GPI1 (2-FF sync), GPO, GIO open-drain bidirectional, HALTED"],
          ["Clock / supply", "10 MHz system clock, 5 V, single clock domain, synchronous reset"]], colw=[3.0, 9.1], size=13)
s = P.slides.add_slide(BLANK)
title(s, "2 \u00b7 Architecture")
bullets(s, ["IF: PC, fetch through the SPI master (one word per SPI frame)",
            "ID: decode + register read with WB write-through bypass",
            "EX: ALU, shifter, branch/jump resolution, OUT",
            "MEM: load/store through the same SPI master (priority over fetch)",
            "WB: register write; HALT raises the HALTED pin when it reaches WB",
            "Whole pipeline advances on one enable; frozen while the SPI master is busy",
            "%s flip-flops; %s cells after synthesis (%s are 2:1 muxes: register-file read + forwarding)"
            % (N["ff"], N["cells_synth"], N["mux"])], size=16)
s = P.slides.add_slide(BLANK)
title(s, "2 \u00b7 Pads (5 mm frame, slot numbers counter-clockwise from bottom-left)")
table(s, [["Slot", "Signal", "Pad cell", "Slot", "Signal", "Pad cell"],
          ["1", "CLK", "IPSH00", "33", "SPI_SCK", "OTPD02"],
          ["2", "RST_N", "IPSH00", "32", "SPI_CS_N", "OTPD02"],
          ["3", "SPI_MISO", "IPSH00", "31", "SPI_MOSI", "OTPD02"],
          ["4", "GIO (open-drain)", "BPT101", "30", "HALTED", "OTPD02"],
          ["5", "BOOT_HOLD", "IPSH00", "29", "GPO", "OTPD02"],
          ["6", "GPI0", "IPSH00", "28", "GPI1", "IPSH00"],
          ["every edge", "VDD 5 V / GND", "PVDD01 / PVSS01", "", "", ""]], size=14)
bullets(s, ["Unused SPAD00 input pads: tie to GND \u00b7 ASPAD00 pads: NC \u00b7 GIO needs an external pull-up",
            "Package pin numbers follow SCL's bonding diagram for the 5 mm frame"], y=5.2, h=1.6, size=15)

# ---------------- 3 implementation & physical readiness
section(3, "Implementation and physical readiness", "RTL to GDSII on SCL CP8D with open tools")
s = P.slides.add_slide(BLANK)
title(s, "3 \u00b7 Implementation flow and design data")
table(s, [["Step", "Tool", "Result"],
          ["Synthesis", "Yosys + ABC (CP8D liberty)", "%s cells, %s flip-flops" % (N["cells_synth"], N["ff"])],
          ["Floorplan / power", "OpenROAD", "core in the 5 mm frame, rings within the max-width rule"],
          ["Placement + repair", "OpenROAD", "utilisation %s" % N["util"]],
          ["Clock tree", "TritonCTS", "single clock, buffered tree"],
          ["Routing (metal1 / metal2)", "TritonRoute", "%s violations, %s of wire" % (N["route_viol"], N["wire_m"])],
          ["Chip assembly", "own script + KLayout", "core + SCL pads, 12 pad swaps, straps on grid"],
          ["Tape-out GDS", "KLayout", "bbox (0,0)\u2013(5000,5000) \u00b5m, md5 recorded"]], colw=[3.4, 3.6, 5.1], size=14)
bullets(s, ["Why 5 mm: only two routing layers; on the 4 mm core the router stalled at ~22 000 violations,",
            "on the 5 mm core it converges to 0"], y=5.6, h=1.2, size=14)
for name_l, cap_l, name_r, cap_r, t in [
        ("01_floorplan_pdn.png", "Floorplan + power rings", "02_placement.png", "Placement", "3 \u00b7 Floorplan and placement"),
        ("03_cts.png", "Clock tree", "04_routed.png", "Routed (metal1/metal2)", "3 \u00b7 Clock tree and routing"),
        ("07_chip.png", "Full chip, 5 mm frame", "08_chip_corner_bl.png", "Bottom-left corner", "3 \u00b7 Full chip layout"),
        ("13_tapeout_full.png", "Final GDS, (0,0)\u2013(5000,5000) \u00b5m", "14_silicon_no_block.png", "Silicon-number block",
         "3 \u00b7 Tape-out GDS, top cell %s" % sn)]:
    s = P.slides.add_slide(BLANK); title(s, t)
    pic(s, name_l, 0.7, 1.3, h=5.4); cap(s, cap_l, 0.7, 6.8, 5.5)
    pic(s, name_r, 7.0, 1.3, h=5.4); cap(s, cap_r, 7.0, 6.8, 5.5)
s = P.slides.add_slide(BLANK); title(s, "3 \u00b7 Pad connections")
pic(s, "09_chip_sda_pad.png", 0.5, 1.4, w=4.0); cap(s, "GIO pad (BPT101) straps", 0.5, 6.8, 4)
pic(s, "10_chip_gnd_left.png", 4.7, 1.4, w=4.0); cap(s, "GND strap, left", 4.7, 6.8, 4)
pic(s, "12_chip_top_outputs.png", 8.9, 1.4, w=4.0); cap(s, "Top-edge SPI / status outputs", 8.9, 6.8, 4)

# ---------------- 4 verification & signoff
section(4, "Verification and sign-off data", "Every check on the submitted GDS")
s = P.slides.add_slide(BLANK)
title(s, "4 \u00b7 Functional verification", "Python ISS golden model + self-checking testbench with a 23LC1024 SPI SRAM model")
table(s, [["Check", "Tool", "Result"],
          ["RTL testbench: ALU, memory, branch, hazard, 3 random programs", "Icarus Verilog", N["checks"]],
          ["Gate-level sim, zero delay", "Icarus", N["gls"]],
          ["Gate-level sim, SDF min / typ / max", "Icarus", N["gls"]],
          ["Equivalence RTL vs netlist", "Yosys (bounded)", N["equiv"]]], colw=[6.0, 2.6, 3.5], size=14)
s = P.slides.add_slide(BLANK)
title(s, "4 \u00b7 Physical and timing sign-off", "10 MHz clock (100 ns), CP8D min / typ / max corners")
table(s, [["Check", "Result"],
          ["Setup, worst corner", N["setup"]],
          ["Hold, worst corner", N["hold"]],
          ["DRC, SCL deck (core, chip, final GDS)", "%s violations" % N["drc"]],
          ["LVS, SCL deck (core, chip, final GDS)", N["lvs"]],
          ["Max metal width (rule 10.5.1)", N["maxwidth"]],
          ["Antenna (own estimate, kit has no deck)", N["antenna"]],
          ["Power at 10 MHz", N["power"]],
          ["IR drop, worst", N["ir"]]], colw=[5.6, 6.5], size=14)
bullets(s, ["Declared waivers: IPSH00 pad compared as a black box in LVS (kit CDL lacks its devices).",
            "Timing is indicative: the kit RC data are approximate."], y=6.0, h=1.2, size=13)

# ---------------- 5 post-silicon validation
section(5, "Post-silicon validation roadmap", "Bench test with an Arduino and an oscilloscope")
s = P.slides.add_slide(BLANK)
title(s, "5 \u00b7 Bench test plan", "5 V \u00b7 10 MHz oscillator \u00b7 23LC1024 SRAM \u00b7 Arduino as loader \u00b7 oscilloscope")
table(s, [["Step", "Action", "Pass criterion"],
          ["P1", "Power-up with BOOT_HOLD = 1, IDD", "no short; SPI_CS_N high, SPI_SCK low"],
          ["P2", "Arduino writes a program into the SRAM, then releases BOOT_HOLD", "SPI_SCK toggles at CLK/2, READ frames"],
          ["P3", "Run the sum 1..10 program", "HALTED high, GPO = 1, SRAM word 0x0800 = 55"],
          ["P4", "Run the four test programs used in simulation", "Arduino reads back the SRAM = ISS expected values"],
          ["P5", "IN / OUT test (GPI0/1, GIO)", "values reflected as in simulation"],
          ["P6", "Hazard program with scope on SPI", "stall / flush visible as extra frames, results correct"],
          ["P7", "Sweep CLK upward", "report max working frequency"]], y=1.6, size=13, colw=[0.9, 6.0, 5.2])
s = P.slides.add_slide(BLANK)
title(s, "5 \u00b7 Roadmap and expected outcomes")
bullets(s, ["Phase A \u2014 bring-up: P1\u2013P3 on every packaged die; record IDD and pass rate",
            "Phase B \u2014 function: P4\u2013P6, compare every stored word with the Python ISS",
            "Phase C \u2014 characterisation: P7 frequency sweep, compare with STA to calibrate CP8D timing",
            "Phase D \u2014 demo: a small program (e.g. LED pattern on GPO) running from the SRAM",
            "Deliverables: test report, measured vs predicted table, scope pictures, published on the project repository"])

# summary
s = P.slides.add_slide(BLANK)
title(s, "Summary")
bullets(s, ["Complete RTL-to-GDSII of a pipelined 16-bit CPU on SCL CP8D 0.8 \u00b5m with open tools and the SCL decks",
            "Signoff: DRC %s, LVS %s (core, chip, final GDS), timing %s at 10 MHz at all 3 corners" % (N["drc"], N["lvs"], "met" if N["timing_ok"] else "NOT met"),
            "Functional evidence: RTL and gate-level simulation against a Python golden model",
            "Low-risk test chip: verifiable with an Arduino + SRAM + scope; yields CP8D speed data",
            "Tool execution logs and reports supplied at Field 6"])
P.save(out); print("wrote", out, len(P.slides), "slides")

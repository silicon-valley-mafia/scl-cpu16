#!/usr/bin/env python3
"""make_ppt.py <images_dir> <out.pptx> [silicon_no]
Design presentation for the eChipHub tape-out upload (portal Field 5). Organised in the five sections the
eChipHub mail of 2026-12-23 asks for: 1 overview/application, 2 architecture/features, 3 implementation/physical
readiness, 4 verification/signoff, 5 post-silicon validation roadmap. Numbers are those of the submitted run (sig5)."""
import sys, os
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor

img_dir, out = sys.argv[1], sys.argv[2]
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

# title
s = P.slides.add_slide(BLANK)
title(s, "I2C Smart 4-Channel PWM / H-Bridge Controller",
      "eChipHub–SCL MPW Shuttle Program-I  ·  SCL 0.8 µm CMOS (CP8D)  ·  Silicon No. %s" % sn)
bullets(s, ["Designer: Deepesh J (individual submission)",
            "Category: digital",
            "Die: 3 mm × 3 mm, SCL standard 28-pad frame, 28-pin CoB DIP",
            "Flow: Yosys + OpenROAD (OpenLane 1) + KLayout with the SCL CP8D DRC / LVS decks",
            "Signoff: DRC 0 · LVS match · timing met at 10 MHz (3 corners) · gate-level sim pass"], y=2.4, w=8.4, h=4.8)
pic(s, "13_tapeout_full.png", 9.1, 2.3, h=4.0)

# ---------------- 1 overview & application
section(1, "Design overview and application", "What the chip does and where it is used")
s = P.slides.add_slide(BLANK)
title(s, "1 · Problem and intended application")
bullets(s, ["Microcontrollers driving motors, LEDs and power stages spend firmware time on PWM timing,",
            "  and an H-bridge shoots through if a firmware bug turns both switches on together.",
            "This chip moves that timing and safety logic into hardware, controlled over 2 I2C wires:",
            "  4 PWM outputs generated autonomously, glitch-free double-buffered updates",
            "  programmable dead time between complementary outputs (no shoot-through)",
            "  hardware fault pin forces every output LOW, latched, with an interrupt",
            "Uses: DC motor speed/direction via an H-bridge, LED dimming, fan control, teaching labs",
            "Testable with an Arduino and an oscilloscope only, no ATE"])

# ---------------- 2 architecture & features
section(2, "Architecture and key features", "Block diagram, registers, pins")
s = P.slides.add_slide(BLANK)
title(s, "2 · Key features")
table(s, [["Feature", "Value"],
          ["Host interface", "I2C slave, address 0x48–0x4B (pins A0/A1), up to 400 kHz, auto-increment"],
          ["PWM channels", "4 × 8-bit duty, shared 8-bit period and 8-bit prescaler"],
          ["PWM frequency", "f_clk / ((PRESCALE+1)(PERIOD+1)); 10 MHz, 0, 255 → 39.06 kHz"],
          ["Complementary mode", "pairs 0/1 and 2/3, dead band = DEADTIME+1 clocks (0–255)"],
          ["Output invert", "global INV bit"],
          ["Fault input", "FAULT_N, 2-FF synchronised, all outputs LOW, latched, IRQ_N low"],
          ["Fault recovery", "write 1 to STATUS[0]; refused while FAULT_N is still low"],
          ["Bring-up", "ID register 0xA5, live counter readable"],
          ["Clock / supply", "10 MHz system clock, 5 V"]], colw=[3.2, 8.9])
s = P.slides.add_slide(BLANK)
title(s, "2 · Architecture and register map")
bullets(s, ["I2C slave (SCL/SDA, open-drain SDA through the BPT101 pad)",
            "→ register file (11 registers, shadow + active copies)",
            "→ prescaler → 8-bit counter → 4 comparators",
            "→ dead-time units (pairs 0/1, 2/3) → invert → fault gate → pads",
            "FAULT_N → 2-FF sync → latch → IRQ_N",
            "Single clock domain, synchronous active-low reset, 195 flip-flops"], w=5.6, size=16)
table(s, [["Addr", "Register", "Access"], ["0x00", "CTRL: EN, COMP01, COMP23, INV", "RW"],
          ["0x01", "PRESCALE", "RW"], ["0x02", "PERIOD (reset 0xFF)", "RW"], ["0x03–06", "DUTY0–3", "RW"],
          ["0x07", "DEADTIME", "RW"], ["0x08", "STATUS: fault latched / pin / running", "R/W1C"],
          ["0x09", "ID = 0xA5", "RO"], ["0x0A", "COUNT", "RO"]], x=6.5, w=6.3, size=13, colw=[1.0, 4.2, 1.1])
s = P.slides.add_slide(BLANK)
title(s, "2 · Pinout — 28-pin DIP (SCL bonding diagram, one-to-one)")
table(s, [["DIP", "Signal", "Pad cell", "DIP", "Signal", "Pad cell"],
          ["12", "CLK", "IPSH00", "27", "FAULT_N", "IPSH00"],
          ["13", "RST_N", "IPSH00", "28", "IRQ_N", "OTPD02"],
          ["14", "SCL", "IPSH00", "1", "PWM3", "OTPD02"],
          ["15", "SDA (open-drain)", "BPT101", "2", "PWM2", "OTPD02"],
          ["16", "A0", "IPSH00", "3", "PWM1", "OTPD02"],
          ["17", "A1", "IPSH00", "4", "PWM0", "OTPD02"],
          ["9, 23", "VDD 5 V", "PVDD01", "7, 21", "GND", "PVSS01"]], size=14)
bullets(s, ["Unused SPAD00 input pads, DIP 5, 8, 11, 19, 22, 25: tie to GND · ASPAD00 pads, DIP 6, 10, 18, 20, 24, 26: NC",
            "SDA needs an external pull-up; outputs are 4 mA"], y=5.2, h=1.6, size=15)

# ---------------- 3 implementation & physical readiness
section(3, "Implementation and physical readiness", "RTL to GDSII on SCL CP8D with open tools")
s = P.slides.add_slide(BLANK)
title(s, "3 · Implementation flow and design data")
table(s, [["Step", "Tool", "Result"],
          ["Synthesis", "Yosys + ABC (CP8D liberty)", "1057 cells, 195 flip-flops"],
          ["Floorplan / power", "OpenROAD", "core in the 3 mm frame, rings 20 µm (max-width rule)"],
          ["Placement + slew repair", "OpenROAD", "1336 cells after repair"],
          ["Clock tree", "TritonCTS", "17 clock inverters, even depth"],
          ["Routing (metal1 / metal2)", "TritonRoute", "0 violations"],
          ["Logic total / with fillers", "", "1402 cells / 3283 core instances"],
          ["Chip assembly", "own script + KLayout", "core + 28 SCL pads, straps on grid"],
          ["Tape-out GDS", "KLayout", "silicon-number block inserted, md5 recorded"]], colw=[3.4, 3.6, 5.1], size=14)
for name_l, cap_l, name_r, cap_r, t in [
        ("01_floorplan_pdn.png", "Floorplan + power rings", "02_placement.png", "Placement", "3 · Floorplan and placement"),
        ("03_cts.png", "Clock tree", "04_routed.png", "Routed (metal1/metal2)", "3 · Clock tree and routing"),
        ("07_chip.png", "Full chip, 3 mm frame", "08_chip_corner_bl.png", "Bottom-left corner, logo = pad 1", "3 · Full chip layout"),
        ("13_tapeout_full.png", "Final GDS, (0,0)–(3000,3000) µm", "14_silicon_no_block.png", "Silicon-number block", "3 · Tape-out GDS, top cell %s" % sn)]:
    s = P.slides.add_slide(BLANK); title(s, t)
    pic(s, name_l, 0.7, 1.3, h=5.4); cap(s, cap_l, 0.7, 6.8, 5.5)
    pic(s, name_r, 7.0, 1.3, h=5.4); cap(s, cap_r, 7.0, 6.8, 5.5)
s = P.slides.add_slide(BLANK); title(s, "3 · Pad connections")
pic(s, "09_chip_sda_pad.png", 0.5, 1.4, w=4.0); cap(s, "SDA pad (BPT101) strap", 0.5, 6.8, 4)
pic(s, "10_chip_gnd_left.png", 4.7, 1.4, w=4.0); cap(s, "GND strap, left", 4.7, 6.8, 4)
pic(s, "12_chip_top_outputs.png", 8.9, 1.4, w=4.0); cap(s, "Top-edge outputs", 8.9, 6.8, 4)

# ---------------- 4 verification & signoff
section(4, "Verification and sign-off data", "Every check on the submitted GDS")
s = P.slides.add_slide(BLANK)
title(s, "4 · Functional verification")
table(s, [["Check", "Tool", "Result"],
          ["RTL self-checking testbench", "Icarus Verilog", "53 checks, 0 errors"],
          ["RTL simulation (cross-check)", "Cadence Xcelium", "53 checks, 0 errors"],
          ["Gate-level sim, zero delay", "Icarus", "53 / 0"],
          ["Gate-level sim, SDF min / typ / max", "Icarus", "53 / 0 at each corner"],
          ["Gate-level sim, SDF (cross-check)", "Cadence Xcelium", "pass at all corners"],
          ["Equivalence RTL vs netlist", "Yosys (bounded)", "bounded only; GLS is the functional evidence"]],
      colw=[4.4, 3.2, 4.5], size=14)
s = P.slides.add_slide(BLANK)
title(s, "4 · Physical and timing sign-off", "10 MHz clock (100 ns), CP8D min / typ / max corners")
table(s, [["Check", "Result"],
          ["Setup, worst corner (max)", "+62.224 ns slack, met at all 3 corners"],
          ["Hold, worst corner (min)", "+0.546 ns slack, met at all 3 corners"],
          ["DRC, SCL deck (core, chip, final GDS)", "0 violations; re-run with KLayout 0.30.5: 0"],
          ["LVS, SCL deck (core, chip, final GDS)", "netlists match"],
          ["Max metal width (rule 10.5.1)", "0 violations"],
          ["Antenna (own estimate, kit has no deck)", "0 flagged"],
          ["Power at 10 MHz, 20 % activity", "16.1 mW"],
          ["IR drop, worst", "2.73 mV"],
          ["Reproducibility", "independent rebuild: layout identical (KLayout LayoutDiff)"]], colw=[5.6, 6.5], size=14)
bullets(s, ["Declared waivers: clock-root slew above the library max-transition (timing met); IPSH00 pad compared as a",
            "black box in LVS (kit CDL lacks its devices). Timing is indicative: the kit RC data are approximate."],
        y=6.0, h=1.2, size=13)

# ---------------- 5 post-silicon validation
section(5, "Post-silicon validation roadmap", "Bench test with an Arduino and an oscilloscope")
s = P.slides.add_slide(BLANK)
title(s, "5 · Bench test plan", "5 V supply · 10 MHz oscillator · Arduino as I2C master · oscilloscope")
table(s, [["Step", "Action", "Pass criterion"],
          ["P1", "Power-up, IDD in reset", "no short, current in expected range"],
          ["P2", "I2C scan", "ACK at 0x48 + {A1,A0}"],
          ["P3", "Read ID (0x09)", "0xA5"],
          ["P4", "Write / read all registers", "values read back"],
          ["P5", "Program PERIOD/DUTY, EN", "f and duty match the formula"],
          ["P6", "COMP01 + DEADTIME = 9", "10-clock dead band, no overlap"],
          ["P7", "Pull FAULT_N low", "all PWM low, IRQ_N low, STATUS[0] = 1"],
          ["P8", "Clear while held / after release", "refused / cleared, outputs resume"],
          ["P9", "Sweep CLK upward", "report max working frequency"]], y=1.6, size=13, colw=[0.9, 4.8, 6.4])
s = P.slides.add_slide(BLANK)
title(s, "5 · Roadmap and expected outcomes")
bullets(s, ["Phase A — bring-up: P1–P4 on every packaged die; record IDD and the I2C pass rate",
            "Phase B — function: P5–P8, scope captures of PWM, dead band and fault response",
            "Phase C — characterisation: P9 frequency sweep; pre-silicon estimate ~20–26 MHz at the slow corner",
            "  compare measured f_max with STA to calibrate the CP8D timing data",
            "Phase D — application demo: drive a DC motor through an H-bridge and an LED string",
            "Deliverables: test report, measured vs predicted table, scope pictures, published on the project repository"])

# summary
s = P.slides.add_slide(BLANK)
title(s, "Summary")
bullets(s, ["Complete RTL-to-GDSII on SCL CP8D 0.8 µm with open tools and the SCL signoff decks",
            "Signoff clean: DRC 0, LVS match (core, chip, final GDS), timing met at 10 MHz at 3 corners",
            "Functional evidence: RTL and gate-level simulation pass at all delay corners, cross-checked in Xcelium",
            "Useful, low-risk test chip: verifiable with an Arduino + scope; yields CP8D speed data",
            "Tool execution logs and reports supplied at Field 6"])
P.save(out); print("wrote", out, len(P.slides), "slides")

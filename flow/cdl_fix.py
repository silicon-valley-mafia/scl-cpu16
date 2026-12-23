#!/usr/bin/env python3
"""cdl_fix.py -- make the SCL pad CDL readable by KLayout LVS.

io_pad_cp8d.cdl models its resistors as parameterised subcircuits
(.SUBCKT RNW N1 N2 W='W' L='L' / R1 N1 N2 '1000*(L/W)' RNW) and calls them as
"XR1 a b RNW W=45u L=14.5u". KLayout's SPICE reader cannot evaluate W='W', and the
CP8D LVS deck extracts these as resistor *devices* (resistor("RNW", 1000) etc.).
So: drop every parameterised subckt, and turn each call into a plain resistor
device "R<name> a b <sheet*L/W> <MODEL>", the value the deck computes from layout.
usage: cdl_fix.py in.cdl > out.cdl
"""
import re, sys

src = open(sys.argv[1]).read().replace("\r", "")
lines = src.split("\n")
sheet = {}                       # model -> ohm/sq, read from the param subckts themselves
out, skip, cur = [], False, None
for ln in lines:
    m = re.match(r"\s*\.subckt\s+(\S+)\s+.*\bW\s*=\s*'W'", ln, re.I)
    if m:
        skip, cur = True, m.group(1).upper()
        continue
    if skip:
        r = re.search(r"'\s*([\d.]+)\s*\*\s*\(\s*L\s*/\s*W\s*\)\s*'", ln)
        if r:
            sheet[cur] = float(r.group(1))
        if re.match(r"\s*\.ends", ln, re.I):
            skip = False
        continue
    out.append(ln)

def si(v):
    v = v.strip().lower()
    mult = {"f": 1e-15, "p": 1e-12, "n": 1e-9, "u": 1e-6, "m": 1e-3, "k": 1e3}
    return float(v[:-1]) * mult[v[-1]] if v[-1] in mult else float(v)

n = 0
res = []
for ln in out:
    m = re.match(r"\s*X(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+W\s*=\s*(\S+)\s+L\s*=\s*(\S+)\s*$", ln, re.I)
    if m and m.group(4).upper() in sheet:
        name, a, b, mdl, w, l = m.groups()
        val = sheet[mdl.upper()] * si(l) / si(w)
        res.append("R%s %s %s %.6g %s" % (name, a, b, val, mdl.upper()))
        n += 1
    else:
        res.append(ln)
sys.stdout.write("\n".join(res))
sys.stderr.write("cdl_fix: %d resistor calls converted, sheet values %s\n" % (n, sheet))

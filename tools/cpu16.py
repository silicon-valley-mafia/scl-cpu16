#!/usr/bin/env python3
"""cpu16.py -- assembler + instruction-set simulator (ISS) + random-program generator for the CPU16 ISA.

  python3 tools/cpu16.py asm  prog.s  out_prefix   -> out_prefix.hex ($readmemh words) + out_prefix.exp (expected)
  python3 tools/cpu16.py rand seed n  prog.s       -> random ALU/shift/immediate program that stores all registers

.exp lines: "<word addr hex> <value hex>" for every word the program stored, plus "10000 <{gio_oen,gpo}>".
The testbench drives gpi0=1, gpi1=0; gio has an external pull-up, so gio_in = gio_oen.
ISA reference: docs/SPEC.md (v0.2)."""
import re, sys, random

R_FN = {"add": 0, "sub": 1, "and": 2, "or": 3, "xor": 4, "slt": 5, "sltu": 6, "mov": 7}
SH_FN = {"shl": 0, "shr": 1, "sra": 2}
M = 0xFFFF

def sx(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v

def num(t, labels=None):
    t = t.strip()
    if labels is not None and t in labels: return labels[t]
    return int(t, 0)

def reg(t):
    m = re.fullmatch(r"r([0-7])", t.strip().lower())
    if not m: raise ValueError("bad register %r" % t)
    return int(m.group(1))

def assemble(src):
    lines = []
    for ln in src.splitlines():
        ln = ln.split(";")[0].split("#")[0].strip()
        if ln: lines.append(ln)
    def size(ins):
        return 2 if ins.split()[0].lower() == "li" else 1
    labels, pc = {}, 0
    for ln in lines:                      # pass 1
        while ":" in ln:
            l, ln = ln.split(":", 1); labels[l.strip()] = pc; ln = ln.strip()
        if not ln: continue
        op = ln.split()[0].lower()
        if op == ".org": pc = num(ln.split()[1])
        elif op == ".word": pc += 1
        else: pc += size(ln)
    mem, pc = {}, 0
    for ln in lines:                      # pass 2
        while ":" in ln: ln = ln.split(":", 1)[1].strip()
        if not ln: continue
        parts = ln.split(None, 1); op = parts[0].lower()
        a = [x.strip() for x in parts[1].split(",")] if len(parts) > 1 else []
        def emit(w):
            nonlocal pc; mem[pc] = w & M; pc += 1
        def rel(t, bits):
            off = num(t, labels) - (pc + 1)
            if not -(1 << (bits - 1)) <= off < (1 << (bits - 1)): raise ValueError("branch out of range: " + ln)
            return off & ((1 << bits) - 1)
        def mem_op(t):
            m = re.fullmatch(r"(.*)\((r[0-7])\)", t.replace(" ", ""))
            return (num(m.group(1) or "0", labels), reg(m.group(2)))
        if op == ".org": pc = num(a[0] if a else parts[1])
        elif op == ".word": emit(num(a[0], labels))
        elif op in R_FN: emit((reg(a[0]) << 9) | (reg(a[1]) << 6) | ((reg(a[2]) if len(a) > 2 else 0) << 3) | R_FN[op])
        elif op in SH_FN: emit((0xC << 12) | (reg(a[0]) << 9) | (reg(a[1]) << 6) | (reg(a[2]) << 3) | SH_FN[op])
        elif op == "nop": emit(0xE000)
        elif op == "addi":
            i = num(a[2], labels); assert -32 <= i < 32, ln
            emit((1 << 12) | (reg(a[0]) << 9) | (reg(a[1]) << 6) | (i & 63))
        elif op in ("lw", "sw"):
            i, rs = mem_op(a[1]); assert -32 <= i < 32, ln
            emit(((2 if op == "lw" else 3) << 12) | (reg(a[0]) << 9) | (rs << 6) | (i & 63))
        elif op in ("beq", "bne"):
            emit(((4 if op == "beq" else 5) << 12) | (reg(a[0]) << 9) | (reg(a[1]) << 6) | rel(a[2], 6))
        elif op in ("lui", "oril"):
            i = num(a[1], labels); assert 0 <= i < 512, ln
            emit(((6 if op == "lui" else 0xD) << 12) | (reg(a[0]) << 9) | i)
        elif op == "li":
            v = num(a[1], labels) & M
            emit((6 << 12) | (reg(a[0]) << 9) | (v >> 7)); emit((0xD << 12) | (reg(a[0]) << 9) | (v & 127))
        elif op in ("jmp", "jal"): emit(((7 if op == "jmp" else 8) << 12) | rel(a[0], 12))
        elif op == "jr": emit((9 << 12) | (reg(a[0]) << 6))
        elif op == "in": emit((0xA << 12) | (reg(a[0]) << 9))
        elif op == "out": emit((0xB << 12) | (reg(a[0]) << 6))
        elif op == "halt": emit(0xF000)
        else: raise ValueError("unknown instruction: " + ln)
    return mem

def run(image, gpi=(1, 0), max_steps=200000):
    mem = dict(image); r = [0] * 8; pc = 0; gpo, gio_oen = 0, 1; stored = {}; steps = 0
    while True:
        steps += 1
        if steps > max_steps: raise RuntimeError("no HALT within %d instructions" % max_steps)
        w = mem.get(pc, 0); op = w >> 12; rd = (w >> 9) & 7; rs = (w >> 6) & 7; rt = (w >> 3) & 7; fn = w & 7
        A, B = r[rs], r[rd]; pcn = (pc + 1) & M; npc = pcn; wr = None
        if op == 0:
            Bt = r[rt]
            wr = [A + Bt, A - Bt, A & Bt, A | Bt, A ^ Bt, int(sx(A, 16) < sx(Bt, 16)), int(A < Bt), A][fn]
        elif op == 0xC:
            n = r[rt] & 15; v = A
            for _ in range(n):
                v = (v << 1) if fn & 3 == 0 else (v >> 1) if fn & 3 == 1 else ((v >> 1) | (v & 0x8000))
                v &= M
            wr = v
        elif op == 1: wr = A + sx(w, 6)
        elif op == 2: wr = mem.get((A + sx(w, 6)) & M, 0)
        elif op == 3: a = (A + sx(w, 6)) & M; mem[a] = B; stored[a] = B
        elif op in (4, 5):
            if (A == B) == (op == 4): npc = (pcn + sx(w, 6)) & M
        elif op == 6: wr = (w & 511) << 7
        elif op == 0xD: wr = B | (w & 511)
        elif op == 7: npc = (pcn + sx(w, 12)) & M
        elif op == 8: r[7] = pcn; npc = (pcn + sx(w, 12)) & M
        elif op == 9: npc = A
        elif op == 0xA: wr = (gio_oen << 2) | (gpi[1] << 1) | gpi[0]
        elif op == 0xB: gpo, gio_oen = A & 1, (A >> 1) & 1
        elif op == 0xF: return stored, gpo, gio_oen, steps
        if wr is not None and rd: r[rd] = wr & M
        pc = npc

def rand_prog(seed, n):
    rnd = random.Random(seed); out = ["; random program seed %d" % seed]
    for k in range(1, 8): out.append("li r%d, 0x%04x" % (k, rnd.getrandbits(16)))
    for _ in range(n):
        c = rnd.random(); d, s, t = (rnd.randint(1, 7), rnd.randint(0, 7), rnd.randint(0, 7))
        if c < 0.55: out.append("%s r%d, r%d, r%d" % (rnd.choice(list(R_FN)), d, s, t))
        elif c < 0.75: out.append("%s r%d, r%d, r%d" % (rnd.choice(list(SH_FN)), d, s, t))
        elif c < 0.9: out.append("addi r%d, r%d, %d" % (d, s, rnd.randint(-32, 31)))
        else: out.append("%s r%d, %d" % (rnd.choice(["lui", "oril"]), d, rnd.randint(0, 511)))
    out.append("li r1, 0x0800")
    for k in range(8): out.append("sw r%d, %d(r1)" % (k, k))
    out.append("halt")
    return "\n".join(out) + "\n"

if __name__ == "__main__":
    if sys.argv[1] == "asm":
        img = assemble(open(sys.argv[2]).read())
        top = max(img) + 1
        with open(sys.argv[3] + ".hex", "w") as f:
            for a in range(top): f.write("%04x\n" % img.get(a, 0))
        stored, gpo, gio, steps = run(img)
        with open(sys.argv[3] + ".exp", "w") as f:
            for a in sorted(stored): f.write("%04x %04x\n" % (a, stored[a]))
            f.write("10000 %04x\n" % ((gio << 1) | gpo))
        print("%s: %d words, %d instructions executed, %d stores" % (sys.argv[2], top, steps, len(stored)))
    elif sys.argv[1] == "rand":
        open(sys.argv[4], "w").write(rand_prog(int(sys.argv[2]), int(sys.argv[3])))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Programs and golden streams for tb_fetch.sv.  Usage: fetch_model.py <seed> <steps> <file>

A random program of functions (all levels call only higher ones), walked for <steps> instructions.  Lengths come from
tools/isa.py and the instruction's own words.  Now and then a function that is not running is written anew (self-modifying
code).  Some functions lie at addresses that may not be cached (bit 17), some 64 MB above others: the same branch
cache tag.  Records, one per line, five hex fields: op a b c d
  0 word at a is b                     1 at a an instruction of b words, kind c, direct target d (0: none)
  2 b words from a are no instructions any more
  4 executed: pc a, b words, kind c + 8 taken, next pc d
  5 the records 0 to 2 before this one (since the last 4) changed b lines from a on: invalidate them, then go on
  6 end                                7 the program is loaded; a is the first pc, d a number for the bench
Kinds: 0 conditional, 1 jump, 2 call, 3 return, 4 indirect jump, 5 indirect call, 7 not a branch."""
import functools, os, random, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
import isa

look = functools.lru_cache(None)(isa.lookup)
R = random.Random(int(sys.argv[1]))
STEPS = int(sys.argv[2])
out = open(sys.argv[3], "w")

def rec(op, a=0, b=0, c=0, d=0): out.write("%x %x %x %x %x\n" % (op, a, b, c, d))
def is_branch(op):
    return op >> 12 == 6 or op & 0xFF80 == 0x4E80 or op in (0x4E74, 0x4E75, 0x4E77) or op & 0xF0F8 == 0x50C8 \
        or op & 0xFF80 == 0xF280 or op & 0xFFF8 == 0xF248

def ea_words(m, r, long, w):
    """extension words of an effective address; w: the words from its first one on"""
    if m == 5 or (m == 7 and r in (0, 2)): return 1
    if m == 7 and r == 1: return 2
    if m == 7 and r == 4: return 2 if long else 1
    if m == 6 or (m == 7 and r == 3):
        x = w[0]
        return 1 + ({2: 1, 3: 2}.get(x >> 4 & 3, 0) + {2: 1, 3: 2}.get(x & 3, 0) if x & 0x100 else 0)
    return 0

def length(w):
    """words of the instruction that starts with the words w"""
    op = w[0]; e = look(op)
    if e is None: return 1
    z = e.esz or e.sz
    long = {"z": op >> 6 & 3 == 2, "Z": op >> 12 == 2, "L": True}.get(z, False)
    n = 1 + e.nfix
    n += {None: 0, "z": 2 if op >> 6 & 3 == 2 else 1, "B": 1, "W": 1, "L": 2,
          "bcc": {0: 1, 0xFF: 2}.get(op & 0xFF, 0), "trapcc": {2: 1, 3: 2}.get(op & 7, 0), "fbcc": 1 + (op >> 6 & 1)}[e.imm]
    if e.rt == "FPU_GEN" and w[1] >> 13 == 0: return n
    if e.ea0 is not None:
        m, r = op >> 3 & 7, op & 7
        if e.rt == "FPU_GEN" and (m, r) == (7, 4):
            c, f = w[1] >> 13, w[1] >> 10 & 7
            n += 2 * bin(f or 1).count("1") if c == 4 else [2, 2, 6, 6, 1, 4, 1, 0][f] if c == 2 else 0
        elif e.rt == "AM_GEN" and (m, r) == (7, 4): n += 1 if op & 0x100 else 4
        else: n += ea_words(m, r, long, w[n:])
    if e.ea1 is not None: n += ea_words(op >> 6 & 7, op >> 9 & 7, long, w[n:])
    return n

def rw(): return R.getrandbits(16)
def fill(op):
    w = [op] + [rw() for _ in range(12)]
    if R.random() < .7: w = w[:1] + [x & ~0x100 for x in w[1:]]     # mostly brief extensions
    return w[:length(w)]
def plain():
    while True:
        k = R.random()
        if k < .35: op = R.choice((0x1000, 0x2000, 0x3000)) | R.getrandbits(12)
        elif k < .45: op = R.choice((0x203C, 0x23FC, 0x33FC, 0x23F9, 0x2DBC, 0x21B0, 0x2D70, 0x0CB9, 0xF23C, 0xF230, 0xFE3C))
        elif k < .60: op = R.choice((0x7000, 0xD080, 0x5280, 0x2018, 0x4E71)) | R.getrandbits(3)
        else: op = rw()
        if not is_branch(op) and (look(op) is not None or R.random() < .05): return fill(op)

class In: pass
def make(fi, base, room):
    """the instructions of function fi from address base on, at most room words"""
    n = R.randint(4, 70) if fi else 60
    f = []; used = 0
    def add(w, kind=7, **k):
        nonlocal used
        i = In(); i.w = w; i.kind = kind; i.t = None; i.p = 0; i.gap = []; i.__dict__.update(k); f.append(i); used += len(w)
    while len(f) < n and used < room - 40:
        k = R.random(); i = len(f)
        if fi == 0 or k < .05:
            callees = [j for j in range(len(level)) if level[j] > level[fi]]
            if callees and (k < .05 or fi == 0 and k < .7):
                if R.random() < .75: add(fill(R.choice((0x6100, 0x61FF, 0x6120, 0x4EB8, 0x4EB9, 0x4EBA))), 2, call=[R.choice(callees)])
                else: add(fill(R.choice((0x4E90, 0x4EA8, 0x4EB0))), 5, call=[R.choice(callees) for _ in range(3)])
                continue
        if k < .17:
            op = R.choice((0x6000 | R.randint(2, 15) << 8 | R.choice((0, 0xFF, R.randint(1, 254), R.randint(1, 254))), 0x51C8, 0xF280, 0xF2C1, 0xF248))
            add(fill(op), 0, t=[i + R.randint(1, 12)], p=R.choice((0, .02, .1, .5, .9, 1)))
        elif k < .21 and i > 2: add(fill(R.choice((0x51C9, 0x66F0, 0x6E00))), 0, t=[i - R.randint(0, min(i, 10))], p=-R.randint(1, 9))
        elif k < .24: add(fill(R.choice((0x6000, 0x60FF, 0x6010, 0x4EF8, 0x4EF9, 0x4EFA))), 1, t=[i + R.randint(1, 8)])
        elif k < .26: add(fill(R.choice((0x4ED0, 0x4EE8, 0x4EF0))), 4, t=[i + R.randint(1, 8) for _ in range(3)])
        else: add(plain())
        if f[-1].kind in (1, 4) and R.random() < .4:
            f[-1].gap = [rw() for _ in range(R.randint(1, 9))]; used += len(f[-1].gap)
    if fi == 0: add([0x4EF9, rw(), rw()], 1, t=[0])
    else: add(fill(R.choice((0x4E75, 0x4E75, 0x4E74, 0x4E77))), 3)
    a = base
    for i in f: i.a = a; a += 2 * (len(i.w) + len(i.gap))
    for i in f:
        if i.t: i.t = [f[min(t, len(f) - 1)].a for t in i.t]
    return f

NF = 40
level = [0] + sorted(R.randint(1, 10) for _ in range(NF - 1))
base, room, funcs, at = [], [], [], {}
a = 0x10000 + 2 * R.randint(0, 31)
u = 0x20000 + 2 * R.randint(0, 31)
for fi in range(NF):
    n = R.randint(80, 400); k = R.random()
    if k < .1: base.append(u); u += 2 * (n + R.randint(0, 9))
    elif k < .25 and fi > 1: base.append(R.choice(base[1:]) & 0x3FFFFFF | 0x4000000); n = 100
    else: base.append(a); a += 2 * (n + R.choice((0, 3, 200, 900)))
    if any(base[fi] < base[j] + 2 * room[j] and base[j] < base[fi] + 2 * n for j in range(fi)):    # taken: elsewhere
        base[fi] = a; a += 2 * n
    room.append(n)
assert a < 0x20000 and u < 0x30000

def load(fi):
    f = make(fi, base[fi], room[fi]); funcs[fi:fi+1] = [f]
    for i in f:
        for k, x in enumerate(i.w + i.gap): rec(0, i.a + 2 * k, x)
        at[i.a] = i
for fi in range(NF): load(fi)
def statics(fi):
    for i in funcs[fi]:
        t = base[i.call[0]] if i.kind == 2 else i.t[0] if i.kind in (0, 1) else 0
        rec(1, i.a, len(i.w), i.kind, t)
for fi in range(NF): statics(fi)
rec(7, base[0], 0, 0, R.getrandbits(31))

pc, stack, loops = base[0], [], {}
running = [0]
for step in range(STEPS):
    i = at[pc]; seq = pc + 2 * len(i.w); taken = False; nx = seq; smc = None
    if i.kind == 0:
        if i.p < 0:
            loops[pc] = loops.get(pc, 0) + 1; taken = loops[pc] % (1 - i.p) != 0
        else: taken = R.random() < i.p
        if taken: nx = i.t[0]
    elif i.kind in (1, 4): taken = True; nx = R.choice(i.t)
    elif i.kind in (2, 5):
        taken = True; c = R.choice(i.call); nx = base[c]; stack.append(seq); running.append(c)
    elif i.kind == 3: taken = True; nx = stack.pop(); running.pop()
    else:
        r = R.random()
        if r < .004: nx = R.choice([j.a for j in funcs[running[-1]] if j.a >= pc])     # an exception, or so
        elif r < .008: smc = R.randint(1, NF - 1)
    rec(4, pc, len(i.w), i.kind + 8 * taken, nx)
    if smc and smc not in running:
        for j in funcs[smc]: at.pop(j.a)
        rec(2, base[smc], room[smc])
        load(smc); statics(smc)
        first = base[smc] & ~63; rec(5, first, ((base[smc] + 2 * room[smc] - 1 & ~63) - first) // 64 + 1)
    pc = nx
rec(6)

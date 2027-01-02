#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Random programs for lock step with the reference model (doc/VERIFICATION.md section 3); tb/run_rand.sh runs them.

  tools/rand/gen.py <first seed> <count> <directory>            <directory>/r<seed>.hex for each
  tools/rand/gen.py <seed> 1 <directory> --drop 3,7-12          without these groups: to make a failing program small
  tools/rand/gen.py <seed> 1 <directory> --asm [--drop ...]     r<seed>.s too, for tb/asm/ and to read; --list: its groups
  --bank 1, --bank 2                also FPU registers 8 to 31 through BANK (FPU_BANK), two or three operands
  --caches 0, --caches 1            the same programs with both caches off, on, all the time (else CACR is changed too)

A program needs no checks of its own and may do anything but leave its memory: every exception goes on behind the
instruction (tools/rand/frame.s), so all of them run with every option of the core, traced, in user mode and with interrupts.
What keeps the addresses inside: A0-A3 are pointers and only drift (every block sets them again), A7 the same, D7 is 0 to 62
(index, and the counter of loops).  Everything else holds anything; A4 (A5, A6: free) becomes a pointer inside a group.
"""
import contextlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent), str(HERE.parent.parent / 'tb/tools')]
import gen_ammx  # noqa: E402
import gen_x080_rnd as x080  # noqa: E402
import isa  # noqa: E402

R = x080.R                               # one source for everything
rnd, pick = R.randrange, R.choice
CODE, LENS, VBR2 = 0x10000, 0x20000, 0x1C00
PTR, FPX, FPD, FPS, SMALL = 0x2000, 0x2080, 0x2200, 0x2300, 0x2380      # tables: pointers, FP operands, longs of 0 to 62
WORK = 0x7000                            # data in reach of abs.W; the others: the same sets of a 16 KB cache way
AREAS = [WORK] + [0x43000 + 0x4000 * k for k in range(12) if k % 4 != 3]
x080.W, x080.P = WORK - 256, PTR


def chance(p):
    return R.random() < p


def hl(v):
    return [v >> 16 & 0xFFFF, v & 0xFFFF]


# ------------------------------------------------------------------------------------------ items: labels and instructions
class L:                                 # a label
    pass


class Ref:                               # a word that depends on a label: f(label's address, address of the instruction)
    def __init__(self, lab, f):
        self.lab, self.f = lab, f


def rel(lab, at=2):
    """distance from the word at offset `at`"""
    return Ref(lab, lambda t, a: t - a - at)


def ab(lab):
    return [Ref(lab, lambda t, a: t >> 16), Ref(lab, lambda t, a: t)]


def rel32(lab, at=2):
    return [Ref(lab, lambda t, a: t - a - at >> 16), Ref(lab, lambda t, a: t - a - at)]


def I(*w):
    return list(w)


def words(items):
    return sum(len(i) for i in items if type(i) is list)


# ------------------------------------------------------------------------------------------ state of the generator
class St:
    keep = set()                         # registers (0 to 15) that must keep their values just now, beside A0-A3, A7 and D7
    bracket = 0                          # > 0: the stack must balance: no push, pop or change of the stack in use
    dirty = True                         # copyback may be on: no CINV of the data cache


S = St()


@contextlib.contextmanager
def keep(*regs, bracket=False):
    old = S.keep
    S.keep = old | set(regs)
    S.bracket += bracket
    yield
    S.keep = old
    S.bracket -= bracket


def wr_ok(n):
    """may this register (0 to 15) take any value"""
    return n not in S.keep and n not in (7, 8, 9, 10, 11, 15)


def dn():
    return pick([n for n in range(7) if wr_ok(n)])


def an():
    return pick([n for n in (12, 13, 14) if wr_ok(n)]) - 8


def imm(size):
    k = rnd(8)
    v = 0 if k == 0 else (1 << 8 * size) - 1 if k == 1 else 1 << rnd(8 * size) if k == 2 else rnd(256) if k == 3 else R.getrandbits(8 * size)
    return hl(v) if size == 4 else [v if size == 2 or chance(.9) else v | rnd(256) << 8]


def disp():
    k = R.random()
    d = rnd(-8, 9) if k < .5 else rnd(-64, 65) if k < .8 else rnd(-300, 301) if k < .96 else rnd(-1000, 1001)
    return d if chance(.3) else d & ~1 if chance(.4) else d & ~3


# ------------------------------------------------------------------------------------------ effective addresses
def full(idx, base_ok):
    """a full extension word (brief form: bit 8 clear) and its words; idx: the index register and its size bit"""
    if chance(.4):                       # ([bd],Xn*s,od), ([bd,Xn],od) is `ind`; base suppressed
        v = 0x180 | pick([0x20, 0x30])
        w = [PTR + 4 * rnd(32)] if v & 0x10 == 0 else hl(PTR + 4 * rnd(32))
        od = rnd(1, 4)
        v |= od | pick([0, 4]) if chance(.5) else 0x40 | od
        if v & 4 or v & 0x40: v |= idx   # post-indexed, or no index
        else: v = v | 0x40               # (pre-indexed needs an index that is a multiple of 4)
        return [v] + w + ([] if od == 1 else [disp() & 0xFFFF] if od == 2 else hl(disp() & 0xFFFFFFFF))
    if chance(.3) or not base_ok:        # an absolute address in bd
        return [0x1B0 | idx | pick([0, 0, 0x40])] + hl(pick(AREAS) + disp())
    sz = rnd(1, 4)
    return [0x100 | sz << 4 | idx | pick([0, 0, 0x40])] + ([] if sz == 1 else [disp() & 0xFFFF] if sz == 2 else hl(disp() & 0xFFFFFFFF))


def eaw(mode, reg, size, idx=None, simm=None):
    """the extension words of an effective address"""
    if idx is None: idx = 0x7000 | rnd(2) << 11 | rnd(4) << 9
    if mode < 5: return []
    if mode == 5: return [disp() & 0xFFFF]
    if mode == 6: return [idx | rnd(256)] if chance(.65) else full(idx, True)
    if reg == 0: return [WORK + disp()]
    if reg == 1: return hl(pick(AREAS) + disp())
    if reg == 2: return [disp() & 0xFFFF]
    if reg == 3: return [idx | rnd(256)] if chance(.7) else full(idx, True)
    return imm(size) if size <= 4 else [R.getrandbits(16) for _ in range(size // 2)]


def base_ok(mode, reg, ro, force):
    """a memory mode with this register as its base"""
    if force is not None: return mode in (2, 5, 6) and reg == force
    if reg < 4: return True
    return reg == 7 and (not S.bracket or (ro and mode in (2, 5)))


# ------------------------------------------------------------------------------------------ instructions from the rows of isa.py
READS = set('''OP_EA_DN CMP_EA_DN CMPA ADDA SUBA MOVE MOVEA TST BTST_DYN BTST_IMM IMM_CMP MULW DIVW MULL DIVL CHK MOVE_TO_CCR LEA PEA
    BF_TST BF_EXT MOVEM_MR CHK2 CMPM'''.split())
WD9 = set('OP_EA_DN MOVEQ MULW DIVW MOVEP_MR ADDX_R PACK_R UNPK_R'.split())
WA9 = set('MOVEA ADDA SUBA LEA'.split())
WR0 = set('SHIFT_R SWAP EXT EXTB EXTUB EXTUW'.split())
ELSEWHERE = set('''LINK UNLK RTD RTR RTS RTE JSR JMP BSR BCC DBCC FBCC FDBCC MOVE_TO_SR MOVE_TO_USP MOVEC_WR RESET STOP
    FPU_GEN FSAVE FRESTORE MOVE_B MOVEA_B LEA_B LEA_BA QUICK_B CMP_B PERM MACL TOUCH AM_GEN AM_PM'''.split())
SIZE = {'B': 1, 'W': 2, 'L': 4}


class Row:
    def __init__(self, e):
        self.e = e
        self.free = [15 - i for i, c in enumerate(e.pat) if c not in '01']
        self.val = int(''.join(c if c == '1' else '0' for c in e.pat), 2)
        self.mask = int(''.join('01'[c in '01'] for c in e.pat), 2)

    def op(self):
        while True:
            v = self.val
            for b in self.free: v |= rnd(2) << b
            if self.e.sz == 'z' and v >> 6 & 3 == 3: continue
            if any(v & s.mask == s.val for s in self.closer): continue
            if isa.ea_legal(self.e, v): return v


ROWS = [Row(e) for e in isa.T]
for r in ROWS: r.closer = [s for s in ROWS if s is not r and s.mask & r.mask == r.mask and s.val & r.mask == r.val]
PLAIN = [r for r in ROWS if r.e.rt not in ELSEWHERE and r.e.name != 'MOVEX' and not (r.e.rt == 'SR_LOG')]
SIMPLE = set('''OP_EA_DN CMP_EA_DN ADDA SUBA CMPA MOVE MOVEA MOVEQ OP_DN_EA IMM_OP IMM_CMP UNARY NBCD CLR_W TST QUICK QUICK_A QUICK_SA LEA PEA
    SHIFT_R SCC EXT EXTB SWAP'''.split())
COMMON = [r for r in PLAIN if r.e.rt in SIMPLE]
LONG = [r for r in PLAIN if r.e.rt in 'MULW MULL DIVW DIVL BF_TST BF_EXT BF_MOD MOVEM_MR MOVEM_RM SHIFT_M ADDX_M ADDX_R MOVEP_MR MOVEP_RM TAS'.split()]


def row(r=None, force=None, idx=None):
    """one instruction of a row.  force: memory operands with this address register as their base; idx: this index"""
    for _ in range(400):
        q = r or (pick(COMMON) if chance(.55) else pick(LONG) if chance(.3) else pick(PLAIN))
        w = row1(q, force, idx)
        if w: return w
        if r is None: continue
    return None


def row1(q, force, idx):
    e, op = q.e, q.op()
    rt, m, y, x = e.rt, op >> 3 & 7, op & 7, op >> 9 & 7
    size = SIZE[e.esz or (e.sz if e.sz in SIZE else {'z': 'BWL?', 'Z': '?BLW'}.get(e.sz, 'WWWW')[op >> 6 & 3 if e.sz == 'z' else op >> 12 & 3])] \
        if e.sz != 'U' or e.esz else 4
    ro, mem = rt in READS, False
    if e.ea0 is not None:
        if m >= 2: mem = True
        if 2 <= m < 7 and not base_ok(m, y, ro, force): return None
        if m == 7 and force is not None and y < 4: return None
        if m < 2 and not ro and not wr_ok(op & 15): return None
    if e.ea1 is not None:
        m1 = op >> 6 & 7
        mem |= m1 >= 2
        if 2 <= m1 < 7 and not base_ok(m1, x, False, force if m < 2 or m == 7 else None): return None
        if m1 == 0 and not wr_ok(x): return None
    if force is not None and not mem: return None
    if idx is not None and 6 not in (m if e.ea0 is not None else -1, op >> 6 & 7 if e.ea1 is not None else -1): return None
    if e.fea:                            # two registers with (An)+, -(An)
        if force is not None or y > 3 or (x > 3 and rt != 'MOVE16'): return None
    if rt in WD9 and not wr_ok(x) or rt in WA9 and not wr_ok(8 + x) or rt in WR0 and not wr_ok(y): return None
    if rt in ('QUICK_A', 'QUICK_SA') and not wr_ok(8 + y) and (y == 7 and S.bracket or 8 + y in S.keep): return None
    if rt == 'MOVE_FROM_USP' and not wr_ok(8 + y): return None
    if rt in ('PEA',) and S.bracket: return None
    if rt.startswith('EXG') and not (wr_ok(x + 8 * (rt == 'EXG_AA')) and wr_ok(y + 8 * (rt != 'EXG_DD'))): return None
    if rt == 'TRAP' and op & 15 == 0: return None
    if rt == 'CACHE_OP' and not op & 0x20 and op & 0x40 and S.dirty: return None
    if rt in ('MOVEP_MR', 'MOVEP_RM') and (y > 3 or force is not None): return None
    w = [op]
    d, d2, any_ = dn(), dn(), rnd(16)
    if rt == 'MOVES': w += [(8 | y if m in (3, 4) and chance(.3) else any_) << 12 | 0x800 if chance(.5) else pick([d, 8 + an()]) << 12]
    elif rt == 'CHK2': w += [any_ << 12 | rnd(2) << 11]
    elif rt == 'CAS': w += [rnd(8) << 6 | d]
    elif rt == 'CAS2': w += [(8 | rnd(4)) << 12 | rnd(8) << 6 | d, (8 | rnd(4)) << 12 | rnd(8) << 6 | d2]
    elif rt in ('MOVEM_RM', 'MOVEM_MR'):
        l = R.getrandbits(16) & (R.getrandbits(16) if chance(.7) else 0xFFFF)
        if rt == 'MOVEM_MR': l &= sum(1 << n for n in range(16) if wr_ok(n))
        w += [l]
    elif rt in ('MULL', 'DIVL'): w += [d << 12 | rnd(4) << 10 | d2]
    elif rt.startswith('BF_'):
        o = rnd(32) if chance(.6) else 0x20 | (7 if mem else rnd(8))
        w += [(d if rt == 'BF_EXT' else rnd(8)) << 12 * (rt == 'BF_EXT' or op >> 8 & 7 == 7) | o << 6 | (rnd(32) if chance(.7) else 0x20 | rnd(8))]
        if not (rt == 'BF_EXT' or op >> 8 & 7 == 7): w[1] = o << 6 | w[1] & 63
    elif rt == 'MOVEC_RD': w += [pick([d, 8 + an()]) << 12 | pick(CREG)]
    elif rt == 'MOVE16' and e.nfix: w += [0x8000 | rnd(4) << 12]
    elif rt in ('FSCC', 'FTRAPCC'): w += [rnd(32)]
    elif e.nfix: raise SystemExit('gen.py: extension words of ' + rt)
    if e.imm == 'z': w += imm(size)
    elif e.imm == 'B': w += [rnd(256)]
    elif e.imm == 'W': w += [disp() & 0xFFFF if rt.startswith('MOVEP') else R.getrandbits(16)]
    elif e.imm == 'L': w += hl(pick(AREAS) + disp())
    elif e.imm == 'trapcc': w += [R.getrandbits(16) for _ in range({2: 1, 3: 2}.get(op & 7, 0))]
    if e.ea0 is not None and m >= 5: w += eaw(m, y, size, idx)
    if e.ea1 is not None and m1 >= 5: w += eaw(m1, x, size, idx)
    return I(*w)


CREG = [0, 1, 2, 3, 4, 5, 6, 7, 0x800, 0x801, 0x803, 0x804, 0x805, 0x806, 0x807, 0x81C, 0x81D, 8, 0x802, 0x808]


# ------------------------------------------------------------------------------------------ FPU, AMMX, 68080 integer
HARD = [0x0E, 0x0E, 0x1D, 0x1D, 0x0F, 0x0F, *range(0x30, 0x38), 0, 4, 0x18, 0x1A, 0x20, 0x22, 0x23, 0x24, 0x27, 0x28, 0x38, 0x3A, 0x40, 0x41, 0x44, 0x45, 0x58, 0x5A, 0x5C, 0x5E, 0x60, 0x62, 0x63, 0x64, 0x66, 0x67, 0x68, 0x6C, 1, 3]
FAST = [0, 0x22, 0x23, 0x28, 0x38, 0x22, 0x23, 0x62, 0x66, 0x63, 0x67, 0x44]
FSIZE = [4, 4, 12, 12, 2, 8, 1, 12]


def fea(size, dest, an_ok=False):
    """(the six bits, the words) of an FPU operand of `size` bytes"""
    while True:
        m, y = rnd(8), rnd(8)
        if m == 0 and (size <= 4 or size == 8 and chance(.3)) and (not dest or wr_ok(y)): break
        if m == 1 and an_ok and (not dest or wr_ok(8 + y)): break
        if 2 <= m < 7 and base_ok(m, y, not dest, None): break
        if m == 7 and y < (2 if dest else 5):
            if not dest and y == 1 and size in (4, 8, 12):       # the table: numbers of every kind
                return 0x39, hl({4: FPS, 8: FPD, 12: FPX}[size] + size * rnd(32))
            break
    return m << 3 | y, eaw(m, y, size)


def fpu():
    i = fpu0()
    if not MIX['bank'] or i[0] >> 6 != 0x3C8 or i[1] >> 13 > 3 or chance(.4): return i
    cls, p = i[1] >> 13, 0x7100
    a, b, c = rnd(4), rnd(4), rnd(32) if MIX['bank'] == 2 and chance(.5) else 0
    if chance(.96):                                              # mostly one that is legal
        if cls == 2: a = 0
        if cls == 3: b = c = 0
        if i[1] & 0x38 == 0x38: c = 0
    return [p | (c & 7) << 9 | (c >> 3) << 4 | a << 2 | b] + i


def fpu0():
    k = R.random()
    d, s = rnd(8), rnd(8)
    opm = pick(FAST) if chance(.6) else pick(HARD) if chance(.9) else rnd(128)
    if k < .4: return I(0xF200, s << 10 | d << 7 | opm)
    if k < .7:
        f = pick([0, 1, 2, 4, 5, 5, 6]) if chance(.95) else 3
        e, w = fea(FSIZE[f], False)
        return I(0xF200 | e, 0x4000 | f << 10 | d << 7 | opm, *w)
    if k < .86:
        f = pick([0, 1, 2, 4, 5, 6]) if chance(.95) else pick([3, 7])
        e, w = fea(FSIZE[f], True)
        return I(0xF200 | e, 0x6000 | f << 10 | s << 7 | (rnd(128) if f in (3, 7) else 0), *w)
    if k < .94:
        sel, store = rnd(1, 8), rnd(2)
        n = bin(sel).count('1')
        if n == 1 and sel == 4 and not store:                    # FPCR: mostly without traps
            return I(0xF23C, 0x9000, *hl(rnd(16) << 4 | (R.getrandbits(8) << 8 if chance(.3) else 0)))
        e, w = fea(4 * n, store, sel == 1)
        if e >> 3 == 0 and n > 1: e, w = 0x10 | rnd(4), []
        return I(0xF200 | e, (0xA000 if store else 0x8000) | sel << 10, *w)
    if k < .97:
        store, m = rnd(2), rnd(4)
        y, l = rnd(4), rnd(256) & rnd(256)
        if m & 1: l = rnd(8) << 4                                # a list in Dn
        mode = pick([4] if m < 2 else [2, 5, 6] + [3] * (not store)) if store else pick([2, 3, 5])
        if not store: m |= 2
        return I(0xF200 | mode << 3 | y, 0xC000 | store << 13 | m << 11 | l, *eaw(mode, y, 12))
    if k < .98: return I(0xF200, 0x5C00 | d << 7 | rnd(64))      # FMOVECR
    r = pick([r for r in ROWS if r.e.rt in ('FSCC', 'FTRAPCC')])
    return row(r)


def fpdec():
    """an FPU instruction; or FCMP or FTST and its FBcc, over an instruction or none"""
    if chance(.78): return fpu()
    opm = pick([0x38, 0x38, 0x3A])
    if chance(.6): c = I(0xF200, rnd(8) << 10 | rnd(8) << 7 | opm)
    else:
        f = pick([0, 1, 2, 4, 5, 5, 6])
        e, w = fea(FSIZE[f], False)
        c = I(0xF200 | e, 0x4000 | f << 10 | rnd(8) << 7 | opm, *w)
    l = L()
    return [c] + [row() for _ in range(pick([0, 0, 0, 0, 1, 2]))] + [I(0xF280 | rnd(32), rel(l))] + [fpu() if chance(.3) else row() for _ in range(rnd(3))] + [l]


AM = sorted(set(gen_ammx.OPS.values()))


def ammx():
    """(sometimes with a B register as a pointer, set right in front of it)"""
    if chance(.06):                                              # PADDW, some clocks, STORE of its result
        n, b = rnd(8, 32), rnd(32)
        return [I(0xFE00 | (b >> 4) << 7 | (n >> 4) << 6 | rnd(8), (b & 15) << 12 | (n & 15) << 8 | 0x11)] + \
            [I(0x7000 | dn() << 9 | rnd(256)) for _ in range(rnd(7))] + [I(0xFE10 | (n >> 4) << 7 | rnd(4), (n & 15) << 12 | 4)]
    pre = []
    while True:
        code = pick(AM) if chance(.98) else rnd(256)
        b, d, m, y, a = rnd(32), rnd(32), pick([0, 0, 1, 1, 2, 3, 4, 5, 6, 7]), rnd(8), rnd(2)
        v = a << 4 | m << 3 | y
        dest = 4 <= code <= 7 or 0x24 <= code <= 0x26
        if code == 1: b = 0
        if code == 4: d = rnd(2)
        if code in (2, 3, 0x2A, 0x1E, 0x28): b = 0
        if code in (2, 3, 0x2A): m, y = rnd(2), pick([0, 4])
        if code in (2, 3, 0x1C, 0x1D, 0x1E): d &= ~1
        if code == 0x26: d &= 15
        if not dest and any(n < 8 and not wr_ok(n) for n in (d, d + 1 if code in (2, 3, 0x1C, 0x1D, 0x1E) else d)): continue
        if dest and m == 0 and not a and not wr_ok(y): continue
        w = []
        if m == 7:
            if dest: a, y = 0, rnd(2)
            else: y, a = pick([(0, 0), (1, 0), (2, 0), (3, 0), (4, 0), (4, 1)])
            if y == 4: w = [R.getrandbits(16) for _ in range(1 if a else 4)]
            else: w = eaw(7, y, 8)
        elif m >= 2:
            if a:                                                # LEA (An),Bn first
                pre = [I(0x4150 | y << 9 | rnd(4))]
            elif not base_ok(m, y, not dest, None): continue
            w = eaw(m, y, 8)
        break
    if chance(.05):                                              # VPERM
        d = pick([n for n in range(32) if n > 7 or wr_ok(n)])
        return [I(*gen_ammx.vperm(R.getrandbits(32), rnd(32), rnd(32), d))]
    if chance(.04):                                              # LOADI, STOREI: the number in D0-D6
        c, n = dn(), pick([rnd(7), 12, rnd(16, 24), rnd(40, 64)])
        if n < 16 and (not wr_ok(n) or n == c): n = 50
        e = 0xFE10 | rnd(4) | pick([0, 8, 0x10])
        return [I(0x7000 | c << 9 | n), I(e, 0x1000 | c << 8 | 1) if chance(.5) else I(e, c << 12 | 0x104)]
    return pre + [I(0xFE00 | a << 8 | (b >> 4) << 7 | (d >> 4) << 6 | m << 3 | y, (b & 15) << 12 | (d & 15) << 8 | code, *w)]


buf = []
x080.emit = lambda w, may_trap=False: buf.append(I(*[v & 0xFFFF for v in w]))
MORE80 = lambda: x080.emit([0x0EBC, rnd(7) << 12 | rnd(4) << 6 | 0x10, rnd(0x10000), rnd(0x10000)])    # MOVEX.L #
X080 = [MORE80] + [x080.bank] * 7 + [x080.bregs] * 5 + [x080.e00] * 7 + [x080.misc] * 3 + [x080.acc] + [x080.plain] * 5


def int80():
    if S.keep: return [row()]                                    # (its functions know nothing of `keep`)
    while True:
        buf.clear()
        pick(X080)()
        if buf and not (S.bracket and buf[0][0] == 0x4FEF): return list(buf)


def junk():
    """a word that is no instruction: line A, line F, illegal"""
    while True:
        op = pick([rnd(0x10000), 0xA000 | rnd(4096), 0xF000 | rnd(4096), 0x4AFC])
        if op >> 8 & 0xF1 != 0x71 and op & 0xFE00 != 0xFE00 and isa.lookup(op) is None: return I(op)


def pointer():
    """A0-A3 move a little"""
    k, x, y = rnd(5), rnd(4), rnd(4)
    if k == 0: return I(pick([0x5048, 0x5088]) | rnd(8) << 9 | rnd(2) << 8 | x)                       # ADDQ, SUBQ
    if k == 1: return I(0x41E8 | x << 9 | y, rnd(-32, 33) & 0xFFFF)                               # LEA
    if k == 2: return I(0x2048 | x << 9 | y)                                                     # MOVEA.L
    if k == 3: return I(0xD1FC ^ rnd(2) << 14 | x << 9, *hl(rnd(100)))                            # ADDA.L, SUBA.L #
    return I(0xC148 | x << 9 | y)                                                                # EXG


MIX = {'bank': 0}                              # the weights of this program: set by program()


def one():
    """an ordinary instruction (a list of items)"""
    f = R.choices(*MIX['one'])[0]
    r = f()
    return r if type(r[0]) is not int else [r]


def some(a, b):
    return [i for _ in range(rnd(a, b)) for i in one()]


# ------------------------------------------------------------------------------------------ groups
CC = list(range(2, 16))


def bcc(cc, body, l):
    """a branch over `body` to l; None if no form reaches it"""
    n = 2 * words(body)
    k = rnd(6)
    if k < 4 and 0 < n < 126: return I(Ref(l, lambda t, a, c=cc: 0x6000 | c << 8 | (t - a - 2 & 0xFF)))
    if n >= 128 and n < 250 and k < 5: return I(Ref(l, lambda t, a, c=cc: 0x6000 | c << 8 | (t - a - 2 ^ 0x81) & 0xFF))      # Bcc.S+ (68040: address error)
    return I(0x60FF | cc << 8, *rel32(l)) if k == 5 else I(0x6000 | cc << 8, rel(l))


def g_branch():
    l = L()
    body = some(1, 4) if chance(.85) else some(14, 30)
    pre = [row(pick(LONG))] if chance(.3) else []
    if chance(.15):                                              # on an FP condition
        return pre + [fpu(), I(0xF280 | rnd(32), rel(l)) if chance(.7) else I(0xF2C0 | rnd(32), *rel32(l))] + body + [l]
    if chance(.2): body = [I(*[rnd(0x10000) for _ in range(rnd(1, 12))])]; return pre + [bcc(0, body, l)] + body + [l]      # BRA over anything
    return pre + [bcc(pick(CC), body, l)] + body + [l]


def g_loop():
    l, n = L(), rnd(1, 7)
    with keep(7):
        body = some(2, 9)
        for _ in range(rnd(3)): body += g_branch() if chance(.6) else g_smc() if chance(.4) else g_call()
    t = [I(0x7E00 | n), l] + body
    k = rnd(10)
    if k < 6: t += [I(0x51CF, rel(l))]                            # DBRA
    elif k < 7: t += [I(0x50CF | pick(CC) << 8, rel(l))]
    elif k < 8: t += [I(0x51CF, Ref(l, lambda x, a: x - a - 1))]  # DBRA.L: an odd displacement (68040: address error)
    elif k < 9: t += [I(0x5387), I(Ref(l, lambda x, a: 0x6E00 | x - a - 2 & 0xFF)) if words(body) < 55 else I(0x6E00, rel(l))]      # SUBQ, BGT
    else: t += [I(0xF24F, rnd(32), rel(l, 4))]                    # FDBcc
    return t + [I(0x7E00 | rnd(63))]


def g_call():
    if not SUBS: return g_branch()
    s, k = pick(SUBS), rnd(7)
    l, a4 = L(), 12 not in S.keep
    if s.kind == 'rtd': arg = [I(0x4878, rnd(32768))] * (s.n // 4)       # PEA abs.W
    elif s.kind == 'rtr':                                        # the return address and a CCR on the stack
        return [I(0x487A, rel(l)), I(0x42E7), I(0x6000, rel(s.lab)), l]
    else: arg = []
    if k < 3 or not a4: c = [I(0x6100, rel(s.lab))]
    elif k == 3: c = [I(0x61FF, *rel32(s.lab))]
    elif k == 4: c = [I(0x4EB9, *ab(s.lab))]
    elif k == 5: c = [I(0x49FA, rel(s.lab)), I(0x4E94)]           # LEA d(PC),A4; JSR (A4)
    else: c = [I(0x287C, *ab(s.lab)), I(0x4EAC, 0)]
    return arg + c


def g_jump():
    l, a4 = L(), 12 not in S.keep
    over = [I(*[rnd(0x10000) for _ in range(rnd(1, 10))])]
    k = rnd(5) if a4 else rnd(2)
    if k == 0: j = [I(0x4EF9, *ab(l))]
    elif k == 1: j = [I(0x4EFA, rel(l))]
    elif k == 2: j = [I(0x49FA, rel(l)), I(0x4ED4)]
    elif k == 3: j = [I(0x4879, *ab(l)), I(0x4E75)]               # PEA, RTS
    else: j = [I(0x4879, *ab(l)), I(0x4EF7, 0x0151)]              # PEA, JMP ([SP]): the pointer just stored
    if k == 4: return j + over + [l, I(0x588F)]
    return j + over + [l]


def g_was():
    """a loop that finds a branch in the first round, something else in its place in the next ones"""
    l, b = L(), L()
    with keep(7): mid, end = some(0, 3), some(0, 3)
    new = pick([0x7000 | dn() << 9 | rnd(256), 0x4E71, 0x6002, 0x6002 | pick(CC) << 8])
    return [I(0x7E00 | rnd(1, 4)), l, I(0x4E71), b, I(pick([0x6002, 0x6002 | pick(CC) << 8])), I(0x4E71)] + mid + \
        [I(0x33FC, new, *ab(b))] + end + [I(0x51CF, rel(l)), I(0x7E00 | rnd(63))]


def g_smc():
    """a store into the code ahead, or behind"""
    if chance(.2) and 7 not in S.keep: return g_was()
    l, d = L(), dn()
    new = pick([0x7000 | d << 9 | rnd(256), 0x5280 | rnd(8) << 9 | rnd(2) << 8 | d, 0xD080 | d << 9 | rnd(8), 0x4E71, 0x4480 | d, 0xE388 | d])
    old = pick([0x7000 | d << 9 | rnd(256), 0x5280 | d, 0x4680 | d, 0x4E71])
    k = rnd(6)
    if 12 in S.keep and k in (1, 2): k = 0
    if k == 0: st = [I(0x33FC, new, *ab(l))]
    elif k == 1: st = [I(0x49FA, rel(l)), I(0x38BC, new)]
    elif k == 2: st = [I(0x287C, *ab(l)), I(0x303C | d << 9, new), I(0x3880 | d)]
    elif k == 3: st = [I(0x303C | d << 9, new), I(0x33C0 | d, *ab(l))]
    elif k == 4: st = [I(0x13FC, new & 255, Ref(l, lambda t, a: t + 1 >> 16), Ref(l, lambda t, a: t + 1))]; old = new & 0xFF00 | rnd(256) & ~1 if new >> 12 == 7 else old
    else: st = [I(0x23FC, new, 0x4E71, *ab(l))]
    if k == 4 and new >> 12 != 7: old = new ^ 0x0E00 if new >> 12 == 5 else new
    with keep(12): mid = [row() for _ in range(rnd(0, 7))]
    return st + mid + [l, I(old), I(0x4E71)]


def g_fresh():
    """an address register, or an index, that has its value only just"""
    if chance(.35):
        k, d = rnd(5), dn()
        if k == 0: pre = [I(0x7000 | d << 9 | rnd(63))]
        elif k == 1: pre = [one()[0], I(0x0280 | d, 0, rnd(63))]
        elif k == 2: pre = [I(0x2039 | d << 9, *hl(SMALL + 4 * rnd(16)))]
        elif k == 3: pre = [I(0xE9C0 | rnd(8), d << 12 | rnd(32) << 6 | 5)]
        else: pre = [I(0x0280 | d, 0, 0x3F0), I(0xE888 | d)]
        with keep(d): return pre + [row() for _ in range(rnd(0, 3))] + [row(None, None, d << 12 | 0x800 | rnd(4) << 9)]
    a, c = PTR + 4 * rnd(32), pick(AREAS) + disp()
    if 12 in S.keep: return [row()]
    k, d = rnd(9), dn()
    if k == 0: pre = [I(0x2879, *hl(a))]
    elif k == 1: pre = [I(0x287C, *hl(c))]
    elif k == 2: pre = [I(0x203C | d << 9, *hl(c)), I(0x2840 | d)]
    elif k == 3: pre = [I(0x49F9, *hl(c))]
    elif k == 4 and wr_ok(13): pre = [I(0x4CF9, 0x3000, *hl(PTR + 4 * rnd(31)))]
    elif k == 5: pre = [I(0x203C | d << 9, *hl(c - 0x1234)), I(0x287C, *hl(0x1234)), I(0xD9C0 | d)]
    elif k == 6: pre = [I(0x203C | d << 9, *hl(c)), I(0xC188 | d << 9 | 4)]
    elif k == 7: pre = [I(0x2848 | rnd(4)), I(0x584C)]
    else: pre = [I(0x23FC, *hl(c), *hl(a)), I(0x2879, *hl(a))]           # (a protected store: the table has a pointer already)
    with keep(12):
        t = pre + [row() for _ in range(pick([0, 0, 0, 1, 1, 2, 3]))]
        for _ in range(rnd(1, 4)): t += [row(None, 4)]
    return t


def g_movem():
    """MOVEM that loads its own base, index"""
    if 12 in S.keep: return [row()]
    d, m = dn(), pick([2, 5, 6, 6])
    l = R.getrandbits(16) & R.getrandbits(16) & sum(1 << n for n in range(16) if wr_ok(n)) | 1 << 12 * chance(.7) | 1 << d
    return [I(0x287C, *hl(pick(AREAS) + disp())), I(0x7000 | d << 9 | rnd(64)),
            I(0x4C84 | rnd(2) << 6 | m << 3, l, *([] if m == 2 else [disp() & 0xFFFF] if m == 5 else [d << 12 | 0x800 | rnd(4) << 9 | rnd(256)]))]


def g_berr():
    """operands where no memory is, some over the end of it"""
    if 12 in S.keep: return [row()]
    if chance(.15):                                              # nor code: h_out in frame.s goes on at A4
        l = L()
        return [I(0x49FA, rel(l)), I(0x4EF9, *hl(0x00100000 + 2 * rnd(0x300000))), l]
    if chance(.15):                                              # a store whose second half is protected
        d = dn()
        with keep(12): return [I(0x203C | d << 9, *hl(0x0400C004)), I(0x4E7B, d << 12 | 7), I(0x287C, *hl(0x03FFFFFD + rnd(3))), row(pick(COMMON), 4) or I(0x2880), I(0x2880)]
    a = pick([0x00100000 + rnd(0x600000), 0x03FFFFFC + rnd(8), 0x04000000 + rnd(1 << 28), 0x80000000 + rnd(1 << 30)])
    with keep(12):
        t = [I(0x287C, *hl(a & ~1 if chance(.6) else a))] + [row() for _ in range(rnd(0, 2))]
        for _ in range(rnd(1, 3)):
            t += [row(None, 4)] + [row() for _ in range(rnd(0, 3))]
    return t


def g_link():
    if 13 in S.keep: return [row()]
    n = -4 * rnd(0, 12) & 0xFFFF
    t = [I(0x4BEF, 0xFFFC)]             # lea -4(sp),a5: a LINK that is skipped leaves the UNLK harmless
    t += [I(0x4E55, n) if chance(.8) else I(0x480D, 0xFFFF if n >> 15 else 0, n)]
    with keep(13, bracket=True): t += some(1, 5)
    return t + [I(0x4E5D)]


def sr_word():
    return rnd(2) << 13 | rnd(4) << 12 & 0x1000 | pick([0, 0, 0, 0, 0x8000, 0x4000]) | pick([0, 0, rnd(8) << 8]) | rnd(32) | pick([0, 0, 0x800])


def g_sr():
    if S.bracket: return some(1, 3)
    k = rnd(6)
    if k < 2: return [I(0x46FC, sr_word())]
    if k == 2: return [I(0x007C, sr_word() & pick([0x871F, 0x8FFF, 0x0800]))]
    if k == 3: return [I(0x027C, pick([0x3FFF, 0xF7FF, 0xF8FF, 0xDFFF, 0xEFFF, 0xFFE0]))]
    if k == 4: return [I(0x0A7C, pick([0x1000, 0x4000, 0x0700, 0x001F, 0x2000, 0x0800]))]
    l, f = L(), pick([0, 0, 0, 0x2000, 0x3000, 0x5000])          # RTE; a format it does not know: vector 14
    return ([I(0x42A7)] if f else []) + [I(0x3F3C, f | rnd(256) * 4), I(0x4879, *ab(l)), I(0x3F3C, sr_word()), I(0x4E73), l]


DTT = [0, 0x0000C000, 0x0000C020, 0x0003C020, 0x0000C040, 0x0000C060, 0x00008020, 0x0000A020, 0x0000A000, 0x00008040]


def cacr():
    v = pick([0x80008000] * 5 + [0x8000, 0x80000000, 0])
    return v if MIX['caches'] is None else 0x80008000 * MIX['caches']


def g_ctl():
    """control registers, caches (in user mode: privilege violations)"""
    k, d = rnd(8), dn()
    lit = lambda v: I(0x203C | d << 9, *hl(v))
    to = lambda c: I(0x4E7B, d << 12 | c)
    if k == 0: return [lit(cacr()), to(2)]
    if k == 1: 
        v = pick(MIX['dtt'])                                     # write protected: only what user mode writes, for the stacks must work
        return [lit(v | 4 if v & 0xE000 == 0x8000 and chance(.3) else v), to(7)]
    if k == 2: return [lit(pick(DTT)), to(pick([4, 5]))]
    if k == 3: return [lit(pick([0, VBR2])), to(0x801)]
    if k == 4: return [I(0x7000 | d << 9 | rnd(8)), to(rnd(2))]
    if k == 5: return [to(pick([3, 0x805, 0x806, 0x807, 0x81C, 0x81D, 0x802, 8]))]
    if k == 6 and not S.dirty and chance(.5): return [I(0xF400 | pick([8, 0x10, 0x18]) | rnd(1, 4) << 6 | rnd(8))]
    if k == 6: return [I(0xF420 | pick([8, 0x10, 0x18]) | rnd(1, 4) << 6 | rnd(8))]
    return [I(0xF498)] if chance(.5) else [junk()]


def g_fsave():
    if S.bracket: return [fpu()]
    with keep(bracket=True): mid = [fpu() for _ in range(rnd(0, 3))]
    return [fpu() for _ in range(rnd(0, 3))] + [I(0xF327)] + mid + [I(0xF35F)]


def g_trap():
    k = rnd(10)
    if k == 9: return [I(0xF23C, 0x9800, 0, 0x8000 | rnd(16) << 4, 0x0100, 0)] + [row(pick([r for r in ROWS if r.e.rt in ('FSCC', 'FTRAPCC')])) for _ in range(2)]     # BSUN enabled, FPSR: NaN
    if k == 8: return [I(0xF23C, 0x9000, 0, R.getrandbits(8) << 8), I(0xF23C, 0x5820 | rnd(8) << 7, pick([0, 0, 3])), fpu()]      # FDIV.B #0 or #3, some traps enabled
    if k < 3: return [junk()]
    if k == 3: return [I(0x4E40 | rnd(1, 16))]
    if k == 4: d = dn(); return [I(0x7000 | d << 9), row(pick([r for r in ROWS if r.e.rt in ('DIVW',)])) if chance(.5) else I(0x80C0 | pick([0, 0x100]) | dn() << 9 | d)]
    if k == 5: return [I(*[v & 0xFFFF for v in pick([w for w in x080.ILLEGAL if w[:2] != [0x0E10, 0xA403]])])]     # (without X080 that is MOVES to A2)
    if k == 6: return [I(0x023C, rnd(32)), I(0x4E76)]             # TRAPV
    l = L(); return [I(0x487A, Ref(l, lambda t, a: t - a - 1)), I(0x4E75), l, I(0x588F)] if not S.bracket else [junk()]       # RTS to an odd address; ADDQ #4,SP


def IRQ(n):
    """8: from here on interrupts at random, 0: no more (with +irq=rand)"""
    return I(0x33FC, n, 0x0300, 0xF172)


def g_rare():
    k = rnd(3)
    if k == 0 and not S.bracket: return [IRQ(8), I(0x4A79, 0x0300, 0xF170), I(0x6704), I(0x4E72, 0x2000 | rnd(4) << 8)]      # STOP, with +irq=rand
    if k == 1: return [I(0x4E70)]
    return [row(pick([r for r in ROWS if r.e.rt in ('MOVES', 'CAS2', 'MOVE16', 'CHK2')]))]


GROUPS = [g_branch, g_loop, g_call, g_jump, g_smc, g_fresh, g_berr, g_link, g_sr, g_ctl, g_fsave, g_trap, g_rare, lambda: some(3, 12), g_movem]


class Sub:
    pass


SUBS = []


def subs():
    SUBS.clear()
    out = []
    for _ in range(rnd(1, 5)):
        s = Sub()
        s.lab, s.kind, s.n = L(), pick(['rts', 'rts', 'rts', 'rtd', 'rtr']), 4 * rnd(1, 4)
        with keep(4 + 8, 7, bracket=True):
            body = some(0, 6)
            if chance(.3): body += g_branch()
            if chance(.4): body += g_call()                      # (those that are there already: no recursion)
        out.append([s.lab] + body + [{'rts': I(0x4E75), 'rtd': I(0x4E74, s.n), 'rtr': I(0x4E77)}[s.kind]])
        SUBS.append(s)
    return out


def preamble(first=False):
    t = [I(0x4E40), I(0x4FF8, 0x3000)]                            # TRAP #0; the stacks
    for reg, v in ((0x804, 0), (0x803, 0x4000), (0x800, 0x5000)):
        if v: t += [I(0x49F8, v), I(0x4E7B, 0xC000 | reg) if reg != 0x800 or chance(.5) else I(0x4E64)]
    t += [IRQ(8 * chance(.35))]
    if chance(.5): t += [i for _ in range(rnd(1, 3)) for i in g_ctl()]
    near = pick(AREAS) + rnd(-256, 256)
    for n in range(4): t += [I(0x41F9 | n << 9, *hl(near + disp() if chance(.6) else pick(AREAS) + (disp() if chance(.5) else 0)))]
    if MIX['bank'] and (first or chance(.6)):                    # (nothing resets FP8 to FP31, and at first no trap is enabled)
        for n in range(8, 32): t += [I(0x7100 | n >> 3, 0xF239, 0x4800 | (n & 7) << 7, *hl(FPX + 12 * rnd(24 if first or chance(.9) else 32)))]
    if chance(.4): t += [I(0xF239, 0xD0FF, *hl(FPX + 12 * rnd(20)))]             # FP0-FP7: ordinary numbers again, mostly
    if chance(.4): t += [I(0xF23C, 0x9000, 0, rnd(16) << 4 | (R.getrandbits(8) << 8 if chance(.3) else 0))]       # FPCR: rounding, traps
    t += [I(0x7E00 | rnd(63))]
    k = R.random()
    sr = 0x2000 if k < .45 else 0 if k < .8 else 0x3000 if k < .9 else sr_word()
    return t + [I(0x46FC, sr | (rnd(8) << 8 if chance(.1) else 0) | (pick([0x8000, 0x8000, 0x4000]) if chance(.15) else 0))]


def program():
    """the groups of a program"""
    S.keep, S.bracket = set(), 0
    # what this program is made of: a mixture, or mostly one kind
    w = [R.random() ** 2 * v for v in (3, 1.2, 1.2, 1.2, .7)]
    MIX['one'] = ([row, int80, fpdec, ammx, pointer], [w[0] + .3] + w[1:])
    MIX['groups'] = [R.random() ** 2 * v for v in (4, 2.5, 2, 1, 1.5, 3, 1.5, 1, 1.5, .8, .5, 1.2, .3, 4, .4)]
    S.dirty = chance(.75)
    MIX['dtt'] = DTT if S.dirty else [v for v in DTT if v & 0x60 != 0x20]
    tail = subs()
    g = [[I(0x203C, *hl(cacr())), I(0x4E7B, 2)]]
    for n in range(MIX['blocks']):
        g.append(preamble(n == 0))
        for _ in range(rnd(4, 14)): g.append(R.choices(GROUPS, MIX['groups'])[0]())
    end = [I(0x4E40), IRQ(0), I(0x4E71), I(0x46FC, 0x2700), I(0x7E3F), I(0x51CF, 0xFFFE), I(0xF478), I(0x4E71), I(0x33FC, 0x600D, 0x0300, 0xF102), I(0x60FE)]
    return g + [end] + tail


# ------------------------------------------------------------------------------------------ the image
def layout(groups, drop):
    """[(address, words)], the labels resolved"""
    at, a, out = {}, CODE, []
    for n, g in enumerate(groups):
        for i in g:
            if type(i) is L: at[i] = a
            elif n not in drop: out.append((a, i)); a += 2 * len(i)
    assert a < CODE + 0xE000, 'too long'
    return [(a, [(w.f(at[w.lab], a) if type(w) is Ref else w) & 0xFFFF for w in i]) for a, i in out]


def ext(sign, e, m):
    return [sign << 15 | e, 0] + [m >> s & 0xFFFF for s in (48, 32, 16, 0)]


def tables():
    """address: words"""
    t = {PTR: [w for _ in range(32) for w in hl(pick(AREAS) + disp())], SMALL: [w for _ in range(16) for w in (0, rnd(63))]}
    f = []
    for n in range(32):
        s, m = rnd(2), 1 << 63 | R.getrandbits(52) << 11
        f += ext(*([(s, 0x3FFF + rnd(-40, 40), m), (s, 0x3FFF + rnd(4), 1 << 63), (s, 0x3FFF + rnd(20), m & ~((1 << 48) - 1)), (s, rnd(0x7FFF), m),
                    (s, 0x3FFF, (1 << 64) - 2048)][n % 5] if n < 24 else
                   [(s, 0, 0), (s, 0x7FFF, 0), (s, 0x7FFF, m | 3 << 62), (0, 0x7FFF, m & ~(1 << 62) | 1 << 40), (s, 0, m >> 9), (s, 0x7FFE, m), (s, 1, m), (s, 0x3C00 + rnd(2), m)][n - 24]))
    t[FPX] = f
    d = lambda e, m: [w for v in ((rnd(2) << 63 | e << 52 | m),) for w in hl(v >> 32) + hl(v & 0xFFFFFFFF)]
    t[FPD] = [w for n in range(32) for w in (d(0x3FF + rnd(-20, 20), R.getrandbits(52)) if n % 2 else d(0x3FF + rnd(8), rnd(16) << 48) if n < 20 else
                                             d(*pick([(0, 0), (0, R.getrandbits(52)), (0x7FF, 0), (0x7FF, 1 << 51), (0x7FF, 5), (1, 0), (0x7FE, (1 << 52) - 1)])))]
    t[FPS] = [w for n in range(32) for w in hl(rnd(2) << 31 | (0x7F + rnd(-20, 20) << 23 | rnd(1 << 23) if n < 20 else pick([0, rnd(1 << 23), 0x7F800000, 0x7FC00000, 0x7F800001, 0x800000, 0x3F800000])))]
    # the data: numbers of all sizes, some of them FP numbers
    for a in AREAS:
        v = []
        while len(v) < 512: v += pick([lambda: [rnd(0x10000)] * 1, lambda: [0], lambda: [0xFFFF], lambda: hl(rnd(100)), lambda: f[6 * (k := rnd(32)):6 * k + 6], lambda: d(0x3FF + rnd(-9, 9), R.getrandbits(52)), lambda: [0x3F80, 0]])()
        t[a - 512] = v
    return t


FRAME = []


def frame():
    if not FRAME:
        with tempfile.TemporaryDirectory() as d:
            subprocess.run([os.environ.get('VASM', '/opt/amiga-cc/vbcc/bin/vasmm68k_mot'), '-quiet', '-Fbin', '-m68040', '-no-opt', '-o', d + '/f', HERE / 'frame.s'], check=True)
            b = Path(d + '/f').read_bytes()
        FRAME.extend(int.from_bytes(b[i:i + 2], 'big') for i in range(0, len(b), 2))
    return FRAME


def image(seed, drop=(), caches=None, blocks=16, bank=0):
    """(groups, code, {address: words})"""
    R.seed(seed)
    MIX['blocks'], MIX['caches'], MIX['bank'] = blocks, caches, bank
    groups = program()
    t = tables()
    code = layout(groups, drop)
    t[VBR2] = frame()[:512]
    t[CODE] = [w for _, i in code for w in i]
    n = [0] * (len(t[CODE]) + 1)
    for a, i in code: n[(a - CODE) // 2] = len(i)
    t[LENS] = [n[i] << 8 | n[i + 1] for i in range(0, len(n) - 1, 2)]
    return groups, code, t


def main(argv):
    drop, caches, bank = set(), None, 0
    if '--bank' in argv:
        i = argv.index('--bank')
        bank = int(argv[i + 1])
        del argv[i:i + 2]
    if '--caches' in argv:
        i = argv.index('--caches')
        caches = int(argv[i + 1])
        del argv[i:i + 2]
    if '--drop' in argv:
        i = argv.index('--drop')
        for p in argv[i + 1].split(','):
            a, _, b = p.partition('-')
            drop |= set(range(int(a), int(b or a) + 1))
        del argv[i:i + 2]
    flags = [a for a in argv if a[:2] == '--']
    first, count, out = [a for a in argv if a[:2] != '--']
    for seed in range(int(first), int(first) + int(count)):
        groups, code, t = image(seed, drop, caches, bank=bank)
        if '--list' in flags: print('groups 0 to %d, subroutines from %d' % (len(groups) - 1, len(groups) - len(SUBS)))
        m = frame() + [0] * (max(a // 2 + len(w) for a, w in t.items()) - len(frame()))
        for a, w in t.items(): m[a // 2:a // 2 + len(w)] = w
        Path(out, 'r%d.hex' % seed).write_text('\n'.join('%04x' % w for w in m) + '\n')
        if '--asm' in flags:
            names = {}
            s = ['; SPDX-License-Identifier: GPL-2.0-or-later', '; Written by tools/rand/gen.py %d%s: only of use in lock step (tb/run_lock.sh).' % (seed, ' --drop ' + ','.join(map(str, sorted(drop))) if drop else ''),
                 "\tinclude\t'../../tools/rand/frame.s'"]
            for a in sorted(t):
                s.append('\torg\t$%X' % a)
                if a != CODE: s += ['\tdc.w\t' + ','.join('$%X' % w for w in t[a][i:i + 24]) for i in range(0, len(t[a]), 24)]
                else: s += ['\tdc.w\t%-40s; %05X %s' % (','.join('$%04X' % w for w in i), b, (lambda e: '%s %s' % (e.name, e.sz) if e else '')(isa.lookup(i[0]))) for b, i in code]
            Path(out, 'r%d.s' % seed).write_text('\n'.join(s) + '\n')


if __name__ == '__main__':
    main(sys.argv[1:])

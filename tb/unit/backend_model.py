#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Programs for tb_backend.sv with what every micro-operation must commit: backend_model.py <seed> <pipes> <file> [flat] [odd]

flat: the groups of two are given as two groups, for a back end with one slot.  odd: jumps through registers and memory also go to
odd addresses: an exception, for which the group's target is that address, and the program goes on at the even one below.
Seed 0 is the directed program, every other seed a random one.  The units beside the ALU are in both: shift, ABCD,
PACK, multiply, AMMX (results that come late), divide and a read of the CCR (they stay in EX).  The model executes the program itself (registers, flags,
memory); it shares nothing with the RTL but the field meanings of uop_t (rtl/ap68040_pkg.sv).  File, numbers in hex:
  G <kind> <slots> <committed> <redirect> <target> <dt>   a group; kind 1: wrong path, offered until the redirect;
                                                          dt: its commit comes dt clocks after the one before (0: any)
  then per slot the fields of FIELDS and EXPECT
  M <addr> <long>    memory at the end, where it changed
  N <addr> <n>       a byte of the noncachable region that is read n times; no other byte of it is read
"""
import random
import sys

M32 = 0xFFFFFFFF
CNT = {1: 0xFFFF, 2: 0xFFFFFFFF}                            # DBcc.W, DBcc.L (68080): the counter's bits
OP = dict(MOV=0, ADD=1, ADDX=2, SUB=3, SUBX=4, CMP=5, AND=6, OR=7, EOR=8, NOT=9, NEG=10, NEGX=11, CLR=12, EXT=13, EXTB=14,
          SWAP=15, BTST=30, BCHG=31, BCLR=32, BSET=33, SCC=34, EA=35, BCC=36, DBCC=37, ABCD=17, PACK=20, ASL=22, ASR=23, LSL=24, LSR=25,
          ROL=26, ROR=27, ROXL=28, ROXR=29, SPR=44, MUL=48, DIV=49, MDHI=50, MDRES=51, AM=63)
SHIFTS = 'ASL ASR LSL LSR ROL ROR ROXL ROXR'.split()
U_SH, U_MD, U_AM, U_CT = 1, 2, 4, 5
EX1, EXM, LDH, BS1, BS2, STR, STH, STL = 0, 1, 2, 3, 5, 6, 7, 8          # sub-operations of AM (cond)
T0 = 18
REG, IMM, MEM, ZERO = range(4)
BR_NONE, BR_COND, BR_IMM, BR_EA, BR_A, BR_B = range(6)
FIELDS = ('pc ilen op sz cond ccr_we a_src a_reg a_sxw b_src b_reg imm imm_b ag base_v base idx_v idx idx_l scale disp pinc '
          'upd_v upd_reg upd_amt mem msz d_v d_reg br target pred b_upd a_upd opw un n late frd wa wb wd wst swp').split()
EXPECT = 'x_we x_reg x_val x_uwe x_ureg x_uval x_ccr x_st x_sa x_ss x_sd x_taken x_ea'.split() + ['aq']      # (the last is a field)
NC = 0x80000                         # from here on noncachable
TOP = 0xF0000                        # programs stay below; above: instruction fills


def init_long(a):
    return ((a * 0x9E3779B1) ^ (a >> 3)) & M32


def sx(v, bits):
    v &= (1 << bits) - 1
    return (v - (1 << bits) if v >> (bits - 1) else v) & M32


class Cpu:
    def __init__(self):
        self.r = [0] * 32
        self.ccr = 0
        self.mem = {}
        self.nc = {}                                        # reads per noncachable byte
        self.w = [0] * 32                                   # AMMX: E0-E23 from 8 on, below them the upper halves of D0-D7
        self.q = self.p = self.md = self.hi = 0             # its latch, its products; the last 64-bit product or division (None: overflow); MDHI

    def rb(self, a):
        if a not in self.mem:
            return init_long(a & ~3) >> (8 * (3 - (a & 3))) & 0xFF
        return self.mem[a]

    def load(self, a, n):
        return int.from_bytes(bytes(self.rb(a + i) for i in range(n)), 'big')

    def cond(self, c):
        x, n, z, v, cf = [self.ccr >> i & 1 for i in (4, 3, 2, 1, 0)]
        t = [1, not cf and not z, not cf, not z, not v, not n, n == v, not z and n == v][c >> 1]
        return bool(t) != bool(c & 1)

    def alu(self, u, a, b, ea):
        """result (32 bits, merged into b) and new flags, before ccr_we"""
        op, bits = u['op'], 8 << u['sz']
        mask, x, z0 = (1 << bits) - 1, self.ccr >> 4 & 1, self.ccr >> 2 & 1
        old, am, bm = self.ccr, a & mask, b & mask
        nm = {v: k for k, v in OP.items()}[op]
        merge = lambda v: (v & mask) | (b & ~mask & M32)
        nz = lambda v, w=bits: ((v >> (w - 1) & 1) << 3) | ((v & ((1 << w) - 1)) == 0) << 2
        if nm in ('ADD', 'ADDX'):
            t = am + bm + (x if nm == 'ADDX' else 0)
            s = lambda v: v >> (bits - 1) & 1
            v, c = s(am) == s(bm) and s(t) != s(am), t >> bits & 1
            f = nz(t) | v << 1 | c | c << 4
            return merge(t), f & ~4 | (f & 4 if nm == 'ADD' else (f & 4 and z0 << 2))
        if nm in ('SUB', 'SUBX', 'CMP', 'NEG', 'NEGX'):
            l, r = (0, bm) if nm in ('NEG', 'NEGX') else (bm, am)
            t = l - r - (x if nm in ('SUBX', 'NEGX') else 0)
            s = lambda v: v >> (bits - 1) & 1
            v, c = s(l) != s(r) and s(t) != s(l), int(t < 0)
            f = nz(t) | v << 1 | c | (x if nm == 'CMP' else c) << 4
            if nm in ('SUBX', 'NEGX') and not z0:
                f &= ~4
            return (b if nm == 'CMP' else merge(t)), f
        if nm in ('MOV', 'AND', 'OR', 'EOR', 'NOT', 'CLR'):
            t = dict(MOV=am, AND=am & bm, OR=am | bm, EOR=am ^ bm, NOT=~bm & mask, CLR=0)[nm]
            return merge(t), nz(t) | x << 4
        if nm == 'EXT':
            if u['sz'] == 1:
                return b & 0xFFFF0000 | sx(b, 8) & 0xFFFF, nz(b, 8) | x << 4
            return sx(b, 16), nz(b, 16) | x << 4
        if nm == 'EXTB':
            return sx(b, 8), nz(b, 8) | x << 4
        if nm == 'SWAP':
            t = (b << 16 | b >> 16) & M32
            return t, nz(t, 32) | x << 4
        if nm in ('BTST', 'BCHG', 'BCLR', 'BSET'):
            m = 1 << (a & (7 if u['sz'] == 0 else 31))
            return dict(BTST=b, BCHG=b ^ m, BCLR=b & ~m, BSET=b | m)[nm], old & ~4 | (0 if b & m else 4)
        if nm == 'SCC':
            return b & 0xFFFFFF00 | (0xFF if self.cond(u['cond']) else 0), old
        if nm == 'EA':
            return ea, old
        if nm in SHIFTS:
            return self.shift(nm, a & 63, bm, bits, b)
        if nm == 'ABCD':
            s = (a & 255) + (b & 255) + x + (6 if (a & 15) + (b & 15) + x > 9 else 0)
            c = int(s & 0x3F0 > 0x90)
            r = s + 0x60 * c & 255
            return b & ~255 & M32 | r, old & 10 | c << 4 | c | (4 if old & 4 and r == 0 else 0)
        if nm == 'PACK':
            t = a + b & 0xFFFF
            return b & ~255 & M32 | t >> 4 & 0xF0 | t & 15, old
        if nm == 'SPR':
            return b & 0xFFFF0000 | old, old
        if nm == 'MUL':
            s = (lambda v: v - (1 << bits) if v >> (bits - 1) else v) if u['cond'] & 1 else (lambda v: v)
            t = s(am) * s(bm) & 0xFFFFFFFFFFFFFFFF
            if u['cond'] & 2:
                self.md = t
                return 0, nz(t >> 32, 32) & 8 | (t == 0) << 2 | x << 4
            v = u['sz'] == 2 and t >> 32 != (M32 if u['cond'] & 1 and t >> 31 & 1 else 0)
            return t & M32, nz(t, 32) | v << 1 | x << 4
        if nm == 'MDHI':
            self.hi = a
            return None, old
        if nm == 'DIV':
            sg = u['cond'] & 1
            s = lambda v, w: v - (1 << w) if sg and v >> (w - 1) else v
            n, d = s(self.hi << 32 | b, 64) if u['cond'] & 2 else s(b, 32), s(am, bits)
            q = abs(n) // abs(d) * (-1 if (n < 0) != (d < 0) else 1)
            ok = -(1 << (bits - 1)) <= q < 1 << (bits - 1) if sg else q < 1 << bits
            r, q = (n - q * d) & mask, q & mask
            if bits == 32:
                self.md = r << 32 | q if ok else None
            return (r << 16 | q if bits == 16 else q) if ok else None, nz(q, bits) | x << 4 if ok else old & 28 | 2
        if nm == 'MDRES' and self.md is None:
            return None, old
        if nm == 'MDRES':
            return self.md >> (0 if u['cond'] & 1 else 32) & M32, old
        if nm == 'AM':
            return self.ammx(u, a, b), old
        if nm == 'DBCC':
            return (b if self.cond(u['cond']) else b & ~CNT[u['sz']] | (b - 1) & CNT[u['sz']]), old
        return b, old                                       # BCC

    def shift(self, nm, n, v, bits, b):
        x, c, vf, m = self.ccr >> 4 & 1, 0, 0, (1 << bits) - 1
        if nm[:3] == 'ROX':
            c = x
        for _ in range(n):
            t, l = v >> (bits - 1), v & 1
            if nm in ('ASL', 'LSL', 'ROL', 'ROXL'):
                v = v << 1 & m | dict(ROL=t, ROXL=x).get(nm, 0)
                c = t
                vf |= nm == 'ASL' and t != v >> (bits - 1)
            else:
                v = v >> 1 | dict(ROR=l, ROXR=x, ASR=t).get(nm, 0) << (bits - 1)
                c = l
            if nm not in ('ROL', 'ROR'):
                x = c
        return b & ~m & M32 | v, x << 4 | (v >> (bits - 1)) << 3 | (v == 0) << 2 | int(vf) << 1 | c

    def ammx(self, u, a, b):
        ext, opw, sub = u['target'] >> 16, u['target'] & 0xFFFF, u['cond']
        full = lambda r, lo: self.w[r] if r > 7 else (self.w[r] & ~M32) | lo
        rv, rb, rd = (opw >> 4 & 16) | opw & 15, (opw >> 3 & 16) | ext >> 12, (opw >> 2 & 16) | ext >> 8 & 15
        if sub == LDH:
            self.q = a << 32
            return a
        A, B = self.q | a if sub == EXM else full(rv, a), full(rb, b)
        if sub in (EX1, EXM):
            op, n, r = ext & 63, 16 if ext & 1 else 8, 0
            if op in (0x10, 0x11, 0x12, 0x13):              # PADDB, PADDW, PSUBB, PSUBW
                for i in range(0, 64, n):
                    f = lambda v: v >> i & (1 << n) - 1
                    r |= (f(B) + (-f(A) if op & 2 else f(A)) & (1 << n) - 1) << i
            else:                                           # LOAD, PAND, POR, PEOR
                r = {1: A, 8: A & B, 9: A | B, 10: A ^ B}[op]
        elif sub == BS1:
            sg = lambda v, i: (v >> i & 0xFFFF) - (v >> i & 0x8000) * 2
            self.p = sum((sg(A, i) * sg(B, i) & 0xFFFF) << i for i in range(0, 64, 16))
            return 0
        elif sub == BS2:
            r = self.p                                      # PMULL
        elif sub == STR:
            r, rd = B, rv
        else:                                               # STH, STL
            return B >> 32 if sub == STH else B & M32
        self.w[rd] = r
        return r & M32

    def address(self, u):
        i = 0
        if u['idx_v']:
            i = self.r[u['idx']]
            i = (i if u['idx_l'] else sx(i, 16)) << u['scale']
        base = self.r[u['base']] if u['base_v'] else 0
        ea = base if u['pinc'] else (base + i + u['disp']) & M32
        return ea, ((base + sx(u['upd_amt'], 8)) & M32 if u['pinc'] else ea)

    def execute(self, u):
        """commit u; returns (taken, address if taken)"""
        ea, upd = self.address(u)
        n, ld = 1 << u['msz'], 0
        if u['mem'] & 1:
            assert ea + n <= TOP
            ld = self.load(ea, n)
            for i in range(max(ea, NC), ea + n):            # an access may begin in the cachable region
                self.nc[i] = self.nc.get(i, 0) + 1
        def operand(src, reg, imm, own):
            return {REG: upd if own else self.r[reg], IMM: imm, MEM: ld, ZERO: 0}[src]
        a = operand(u['a_src'], u['a_reg'], u['imm'], u['a_upd'])
        if u['a_sxw'] and u['a_src'] in (REG, MEM):
            a = sx(a, 16)
        b = operand(u['b_src'], u['b_reg'], sx(u['imm_b'], 17), u['b_upd'])
        res, fl = self.alu(u, a, b, ea)
        u['x_we'] = u['d_v'] and res is not None            # a division that overflows
        res = b if res is None else res
        taken = u['br'] != BR_NONE
        if u['br'] == BR_COND:
            c = self.cond(u['cond'])
            taken = (not c and b & CNT[u['sz']] != 0) if u['op'] == OP['DBCC'] else c
        tgt = {BR_EA: ea, BR_A: a, BR_B: b}.get(u['br'], u['target'])
        self.ccr = self.ccr & ~u['ccr_we'] | fl & u['ccr_we']
        odd = u['br'] in (BR_EA, BR_A, BR_B) and tgt & 1        # the address register stays
        if u['upd_v'] and not odd:
            self.r[u['upd_reg']] = upd
        if u['swp']:                                        # EXG: the second result comes as an address update
            self.r[u['a_reg']] = b
        if u['x_we']:
            self.r[u['d_reg']] = res
        st = u['mem'] >> 1
        if st:
            assert ea + n <= TOP
            for i in range(n):
                self.mem[ea + i] = res >> (8 * (n - 1 - i)) & 0xFF
        u.update(x_reg=u['d_reg'], x_val=res, x_uwe=u['swp'] or u['upd_v'] and not odd, x_ureg=u['a_reg'] if u['swp'] else u['upd_reg'], x_uval=b if u['swp'] else upd, x_ccr=self.ccr,
                 x_st=st, x_sa=ea if st else 0, x_ss=u['msz'] if st else 0, x_sd=res & ((1 << 8 * n) - 1) if st else 0, x_taken=taken, x_ea=ea)
        return taken, tgt


def uop(**k):
    u = dict.fromkeys(FIELDS + EXPECT, 0)
    u.update(ilen=1, sz=2, msz=2, a_src=ZERO, b_src=ZERO)
    u.update(k)
    if isinstance(u['op'], str):
        u['op'] = OP[u['op']]
    if u['mem'] or u['upd_v']:
        u['ag'] = 1
    return u


def unit(name, **k):
    """a uop of a unit, as ap68080_issue.sv makes it"""
    un = U_SH if name in SHIFTS + ['ABCD', 'PACK'] else U_MD if name in ('MUL', 'DIV', 'MDRES') else U_AM if name == 'AM' else U_CT
    n = {'ROXL': 3, 'ROXR': 3, 'MUL': 4, 'MDRES': 2 if k.get('cond', 0) & 2 else 4, 'DIV': 7, 'MDHI': 0, 'AM': 4}.get(name, 2)
    u = uop(op=name, un=un, n=n, late=name not in ('DIV', 'MDHI', 'SPR'), **k)
    if name == 'AM':
        ext, opw, sub = u['target'] >> 16, u['target'] & 0xFFFF, u['cond']
        rv, rb, rd = (opw >> 4 & 16) | opw & 15, (opw >> 3 & 16) | ext >> 12, (opw >> 2 & 16) | ext >> 8 & 15
        u.update(wa=32 | {BS2: rd}.get(sub, rv) if sub in (EX1, BS1, BS2) else 0, wb=32 | rb if sub != LDH else 0,
                 wd=32 | (rv if sub == STR else rd) if sub in (EX1, EXM, BS2, STR) else 0)
        if sub in (EX1, BS1):
            u.update(a_src=REG, a_reg=rv & 7)
        if sub in (EX1, EXM, BS1, BS2, STR, STH, STL):
            u.update(b_src=REG, b_reg=rb & 7)
        if sub in (EX1, EXM, BS2, STR):
            d = rv if sub == STR else rd
            u.update(d_v=d < 8, d_reg=d & 7)
        if sub in (STH, STL):
            u.update(un=0, n=0, late=0, wst=1, mem=2)
    return u


def words(d, a, b, op=0):
    """the two words of an AMMX instruction: registers a, b, d (0 to 31)"""
    return ((b & 15) << 12 | (d & 15) << 8 | op) << 16 | 0xFE00 | (a & 16) << 4 | (b & 16) << 3 | (d & 16) << 2 | a & 15


CCR = dict(MOV=15, ADD=31, ADDX=31, SUB=31, SUBX=31, CMP=15, AND=15, OR=15, EOR=15, NOT=15, NEG=31, NEGX=31, CLR=15, EXT=15,
           EXTB=15, SWAP=15, BTST=4, BCHG=4, BCLR=4, BSET=4, SCC=0, ABCD=31, ROL=15, ROR=15, ASL=31, ASR=31, LSL=31, LSR=31, ROXL=31,
           ROXR=31)


def reads(u):
    s = set()
    if u['a_src'] == REG and not u['a_upd']:
        s.add(u['a_reg'])
    if u['b_src'] == REG and not u['b_upd']:
        s.add(u['b_reg'])
    return s | adr_regs(u)


def adr_regs(u):
    return ({u['base']} if u['base_v'] else set()) | ({u['idx']} if u['idx_v'] else set())


def writes(u):
    return ({u['d_reg']} if u['d_v'] else set()) | ({u['upd_reg']} if u['upd_v'] else set()) | ({u['a_reg']} if u['swp'] else set())


def reads_flags(u):
    return u['br'] == BR_COND or u['op'] in (OP['SCC'], OP['ADDX'], OP['SUBX'], OP['NEGX'])


SLOT1 = [OP[x] for x in 'MOV ADD SUB CMP AND OR EOR NOT NEG CLR EXT EXTB SWAP BCC DBCC'.split()]


def pairs(a, b):
    """doc/ARCHITECTURE.md section 4, rules 2 to 5, one branch, and what slot 1 can do"""
    return not a['swp'] and not b['swp'] and b['op'] in SLOT1 and not b['a_sxw'] and not b['a_upd'] and b['b_src'] != IMM and b['br'] != BR_B and not (a['br'] and (a['pred'] or b['br'])) and not (a['ag'] and b['ag']) and not (writes(a) & (reads(b) | writes(b))) and \
        not (a['ccr_we'] and reads_flags(b)) and not (a['aq'] and (b['aq'] or b['idx_v'])) and not (b['aq'] and a['idx_v'])


class Gen:
    def __init__(self, seed, pipes, out, flat=False, odd=False):
        self.rnd, self.pipes, self.out, self.flat, self.odd = random.Random(seed), pipes, out, flat, odd
        self.c, self.pc, self.hot = Cpu(), 0x1000, None
        self.dregs = self.rnd.sample(range(8), 5)
        self.pool = [self.rnd.randrange(0x4000) & ~63 for _ in range(3)]
        self.mix = self.rnd.choice((0, 0.2, 0.5, 0.8))     # share of the units

    # ------------------------------------------------------------ one micro-operation
    def target(self):
        """an address to access: a few hot bytes, one cache set with six tags, anywhere, or noncachable"""
        r, x = self.rnd, self.rnd.random()
        if x < 0.55:
            return self.pool[0] + r.randrange(64) // r.choice((1, 4)) * r.choice((1, 1, 4)) % 96
        if x < 0.75:
            return self.pool[1] + 0x4000 * r.randrange(6) + r.randrange(80)
        if x < 0.92:
            return r.randrange(0x40000)
        return NC + r.randrange(0x200)

    def addq(self, A, move=False):
        """ADDQ or SUBQ to An, or MOVEA.L Rn,An, for a pair"""
        self.hot = A
        if move:
            return uop(op='MOV', a_src=REG, a_reg=self.rnd.randrange(16), imm=0, d_v=1, d_reg=A, aq=1, pc=self.pc, opw=self.rnd.getrandbits(16), ilen=1)
        return uop(op='ADD', a_src=IMM, imm=self.rnd.choice((-8, -4, -2, -1, 1, 2, 4, 8)) & M32, a_reg=A, b_src=REG, b_reg=A, d_v=1, d_reg=A, aq=1,
                   pc=self.pc, opw=self.rnd.getrandbits(16), ilen=1)

    def pointer(self, n):
        c = [i for i in range(8, 18) if 0x100 <= self.c.r[i] < TOP - 0x100]
        if self.hot in c and self.rnd.random() < 0.5:       # what an ADDQ in one of the last groups wrote
            return self.hot
        return self.rnd.choice(c) if c else None

    def ea(self, u, n, wrong=False):
        r = self.rnd
        x = r.random()
        p = self.pointer(n)
        u['ag'] = 1
        if x < 0.4 and p is not None:
            if x < 0.25:                                    # (An)+
                u.update(base_v=1, base=p, pinc=1, upd_v=1, upd_reg=p, upd_amt=n)
            else:                                           # -(An)
                u.update(base_v=1, base=p, disp=-n & M32, upd_v=1, upd_reg=p, upd_amt=-n & 0xFF)
            return
        t = self.target() if not wrong or x < 0.9 else r.getrandbits(32)
        v = 0
        if r.random() < 0.8:
            b = r.choice(self.dregs + list(range(8, 16)))
            u.update(base_v=1, base=b)
            v += self.c.r[b]
        if r.random() < 0.4:
            i, l, s = r.choice(self.dregs + list(range(8, 16))), r.randrange(2), r.randrange(4)
            u.update(idx_v=1, idx=i, idx_l=l, scale=s)
            v += (self.c.r[i] if l else sx(self.c.r[i], 16)) << s
        u['disp'] = (t - v) & M32

    def units(self, wrong):
        """an instruction of a unit: one to three uops"""
        r, D, S = self.rnd, self.rnd.choice(self.dregs), self.rnd.choice(self.dregs)
        k, x = dict(pc=self.pc, opw=0x4C00), r.random()
        W = lambda: r.choice([r.randrange(8, 32)] * 2 + self.dregs)
        def mem(u):
            t = self.target()
            u.update(ag=1, disp=t)
            return u
        if x < 0.3:
            o, s = r.choice(SHIFTS), r.choice((REG, IMM))
            return [unit(o, sz=r.randrange(3), ccr_we=CCR[o], a_src=s, a_reg=S, imm=r.randrange(1, 9), b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)]
        if x < 0.34:
            return [unit('ABCD', sz=0, ccr_we=31, a_src=REG, a_reg=S, b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)]
        if x < 0.38:
            return [unit('PACK', sz=0, a_src=IMM, imm=r.getrandbits(16), b_src=REG, b_reg=S, d_v=1, d_reg=T0, **k),
                    uop(op='MOV', sz=0, a_src=REG, a_reg=T0, b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)]
        if x < 0.54:
            sz = r.randrange(1, 3)
            u = unit('MUL', sz=sz, msz=sz, cond=r.randrange(2), ccr_we=15, a_src=REG, a_reg=S, b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)
            if r.random() < 0.3:
                u.update(a_src=MEM, mem=1)
                self.ea(u, 1 << sz, wrong)
            return [u]
        if x < 0.62:
            return [unit('MUL', cond=2 + r.randrange(2), ccr_we=15, a_src=REG, a_reg=S, b_src=REG, b_reg=D, **k),
                    unit('MDRES', cond=0, d_v=1, d_reg=S, **k), unit('MDRES', cond=1, d_v=1, d_reg=D, **k)]
        if x < 0.65:
            if r.random() < 0.5:
                return self.divl(D, S, r.randrange(4), r.randrange(1, 1 << r.randrange(1, 33)), r.choice(self.dregs), **k)
            return [unit('DIV', sz=1, cond=r.randrange(2), ccr_we=15, a_src=IMM, imm=r.randrange(1, 1 << r.randrange(1, 17)), b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)]
        if x < 0.68:
            return [unit('SPR', sz=1, imm=0x21, b_src=REG, b_reg=D, d_v=1, d_reg=D, **k)]
        if x < 0.8:
            return [unit('AM', cond=EX1, target=words(W(), W(), W(), r.choice((1, 8, 9, 10, 16, 17, 18, 19))), **k)]
        if x < 0.86:
            w = words(W(), W(), W(), 0x1B)
            return [unit('AM', cond=BS1, target=w, **k), unit('AM', cond=BS2, target=w, **k)]
        if x < 0.9:
            return [unit('AM', cond=STR, target=words(0, r.choice(self.dregs + [W()]), W(), 4), **k)]
        w = words(W(), 0, W(), r.choice((1, 8, 16, 19)))
        a, b = (LDH, EXM) if x < 0.95 else (STH, STL)
        us = [mem(unit('AM', cond=a, target=w, **k)), mem(unit('AM', cond=b, target=w, **k))]
        if a == LDH:
            for u in us:
                u.update(a_src=MEM, mem=1)
        return us

    def divl(self, D, S, cond, a, H, **k):
        """DIVU.L, DIVS.L #a,Dr:Dq; bit 1 of cond: 64 bits, the high half in H"""
        return [unit('MDHI', a_src=REG, a_reg=H, **k), unit('DIV', cond=cond, ccr_we=15, a_src=IMM, imm=a, b_src=REG, b_reg=D, d_v=1, d_reg=D, **k),
                unit('MDRES', cond=2, d_v=S != D, d_reg=S, **k)]

    def one(self, wrong=False):
        r, D, A = self.rnd, self.rnd.choice(self.dregs), self.rnd.randrange(8, 16)
        src = r.choice(self.dregs + [A])
        sz = r.choice((0, 1, 2, 2))
        x = r.random()
        arith = r.choice(('MOV', 'ADD', 'SUB', 'CMP', 'AND', 'OR', 'EOR', 'ADD', 'SUB', 'MOV'))
        k = dict(pc=self.pc, opw=r.getrandbits(16), ilen=r.randrange(1, 6))
        if x < 0.05:                                        # EXG, also of one register
            s, d = r.choice(((src, D), (D, src), (A, r.randrange(8, 16)), (D, D)))
            return uop(op='MOV', cond=12, a_src=REG, a_reg=s, b_src=REG, b_reg=d, d_v=1, d_reg=d, swp=1, **k)
        if x < 0.24:                                        # register, immediate
            s = r.choice((REG, REG, IMM))
            return uop(op=arith, sz=sz, ccr_we=CCR[arith], a_src=s, a_reg=src, imm=r.getrandbits(32) >> r.choice((0, 24)),
                       b_src=REG, b_reg=D, d_v=arith != 'CMP', d_reg=D, **k)
        if x < 0.32:                                        # one operand, bits
            o = r.choice(('NOT', 'NEG', 'NEGX', 'ADDX', 'SUBX', 'CLR', 'EXT', 'EXTB', 'SWAP', 'BTST', 'BCHG', 'BCLR', 'BSET', 'SCC'))
            sz = 2 if o[0] == 'B' or o in ('SWAP', 'EXTB') else r.choice((1, 2)) if o == 'EXT' else 0 if o == 'SCC' else sz
            return uop(op=o, sz=sz, ccr_we=CCR[o], cond=r.randrange(16), a_src=REG, a_reg=src, b_src=REG, b_reg=D, d_v=o != 'BTST',
                       d_reg=D, **k)
        if x < 0.38:                                        # MOVEA, ADDA register
            w = r.randrange(2)
            return uop(op=r.choice(('MOV', 'ADD', 'SUB')), a_src=REG, a_reg=src, a_sxw=w, b_src=REG, b_reg=A, d_v=1, d_reg=A, **k)
        if x < 0.44:                                        # LEA as an address-register update, or as a result
            u = uop(op='EA', d_v=1, d_reg=A, **k)
            if r.random() < 0.6:
                u = uop(op='BCC', upd_v=1, upd_reg=A, **k)
            t = uop(op=0)
            while True:
                self.ea(t, 4)
                if not t['upd_v']:
                    break
                t = uop(op=0)
            for f in 'ag base_v base idx_v idx idx_l scale disp'.split():
                u[f] = t[f]
            return u
        if x < 0.62:                                        # load, load and operate
            if r.random() < 0.25:
                w = r.randrange(2)
                u = uop(op=r.choice(('MOV', 'ADD')), a_src=MEM, a_sxw=w, msz=1 if w else 2, b_src=REG, b_reg=A, d_v=1, d_reg=A,
                        mem=1, **k)
            else:
                u = uop(op=arith, sz=sz, msz=sz, ccr_we=CCR[arith], a_src=MEM, b_src=REG, b_reg=D, d_v=arith != 'CMP', d_reg=D,
                        mem=1, **k)
            self.ea(u, 1 << u['msz'], wrong)
            if u['upd_v'] and u['d_v'] and u['d_reg'] == u['base'] or u['upd_v'] and u['b_reg'] == u['base']:
                u['b_upd'] = 1                              # ADDA.L (A0)+,A0
                u['b_reg'] = u['base']
            return u
        if x < 0.78:                                        # store
            s = r.choice((REG, REG, REG, IMM))
            u = uop(op='MOV', sz=sz, msz=sz, ccr_we=r.choice((15, 0)), a_src=s, a_reg=src, imm=r.getrandbits(32), mem=2, **k)
            self.ea(u, 1 << sz, wrong)
            if u['upd_v'] and s == REG and r.random() < 0.3:
                u.update(a_reg=u['base'], a_upd=1)
            return u
        if x < 0.88:                                        # load, operate, store
            o = r.choice(('ADD', 'SUB', 'AND', 'OR', 'EOR', 'NOT', 'NEG', 'CLR', 'BCHG', 'BSET', 'ADDX'))
            sz = 0 if o[0] == 'B' else sz
            u = uop(op=o, sz=sz, msz=sz, ccr_we=CCR[o], a_src=r.choice((REG, IMM)), a_reg=src, imm=r.getrandbits(32), b_src=MEM,
                    mem=3, **k)
            self.ea(u, 1 << sz, wrong)
            return u
        return self.branch(k, D, wrong)

    def branch(self, k, D, wrong):
        r, x = self.rnd, self.rnd.random()
        t = r.getrandbits(20) & ~1
        u = uop(op='BCC', br=BR_COND, cond=r.randrange(16), target=t, pred=r.randrange(2), **k)
        if x < 0.15:
            u.update(op=OP['DBCC'], sz=r.choice((1, 2)), b_src=REG, b_reg=D, d_v=1, d_reg=D)
        elif x < 0.25:                                      # BSR
            u.update(br=BR_IMM, op=OP['MOV'], a_src=IMM, imm=(k['pc'] + 4) & M32, mem=2)
            self.ea(u, 4, wrong)
        elif x < 0.35:                                      # JMP
            u.update(br=BR_EA)
            t = uop(op=0)
            self.ea(t, 4)
            for f in 'ag base_v base idx_v idx idx_l scale disp'.split():
                u[f] = t[f]
        elif x < 0.45:                                      # RTS
            u.update(br=BR_A, op=OP['MOV'], a_src=MEM, mem=1)
            self.ea(u, 4, wrong)
        elif x < 0.5:
            u.update(br=BR_B, b_src=REG, b_reg=r.randrange(8, 16))
        return u

    # ------------------------------------------------------------ groups
    def emit(self, us, kind=0, committed=None, redirect=0, target=0, dt=0):
        self.out.append('G %x %x %x %x %x %x' % (kind, len(us), len(us) if committed is None else committed, redirect, target, dt))
        for u in us:
            u['frd'] = 3 if u['op'] in (OP['ADDX'], OP['SUBX'], OP['NEGX'], OP['ABCD'], OP['SPR']) else int(reads_flags(u) or u['op'] == OP['DIV'])
            self.out.append(' '.join('%x' % (int(u[f]) & M32) for f in FIELDS + EXPECT))

    def run(self, u, first=False):
        """execute u on the right path; returns the redirect address, or None if the prediction was right.  first: another one is in its group"""
        c = self.c
        if first:
            pass                                            # predicted not taken (pairs)
        elif u['br'] in (BR_EA, BR_A, BR_B) and self.rnd.random() < 0.7:     # a good prediction
            ea = c.address(u)[0]
            u['target'] = {BR_EA: ea, BR_A: c.load(ea, 4) if u['mem'] else 0, BR_B: c.r[u['b_reg']]}[u['br']]
            u['pred'] = 1
        elif u['br'] == BR_COND and self.rnd.random() < 0.6:
            t = c.cond(u['cond'])
            u['pred'] = int(not t and c.r[u['b_reg']] & CNT[u['sz']] != 0) if u['op'] == OP['DBCC'] else int(t)
        taken, tgt = c.execute(u)
        nxt = (u['pc'] + 2 * u['ilen']) & M32
        self.pc = tgt & ~1 if taken else nxt
        if taken and tgt & 1:
            return tgt
        if u['br'] and (taken != bool(u['pred']) or (taken and tgt != u['target'])):
            return self.pc
        return None

    def ok(self, u):
        ea = self.c.address(u)[0] if u['mem'] or u['br'] == BR_EA else 0
        if u['mem'] and ea + 8 > TOP:
            return False
        # a jump to an odd address is an exception: the programs of tb/asm/ have those
        return self.odd or not (u['br'] in (BR_EA, BR_A, BR_B) and {BR_EA: ea, BR_A: self.c.load(ea, 4) if u['mem'] else 0, BR_B: self.c.r[u['b_reg']]}[u['br']] & 1)

    def group(self, us, dt=0):
        """the uops of one group in program order; what follows a wrong prediction does not commit"""
        red, n = None, 0
        if len(us) > 1:
            us[1]['pc'] = (us[0]['pc'] + 2 * us[0]['ilen']) & M32
        for u in us:
            red, n = self.run(u, n + 1 < len(us)), n + 1
            if red is not None:
                break
        if self.flat:
            for i, u in enumerate(us):
                last = i == n - 1 and red is not None
                self.emit([u], kind=int(i >= n), redirect=last, target=red if last else 0, dt=dt)
        else:
            self.emit(us, committed=n, redirect=red is not None, target=red or 0, dt=dt)
        if red is not None:
            for _ in range(self.rnd.randrange(12)):
                for u in self.units(True) if self.rnd.random() < self.mix else [self.one(wrong=True)]:
                    self.emit([u], kind=1)

    def pick(self):
        while True:
            u = self.one()
            if self.ok(u):
                return u

    def random_program(self, n):
        for i in range(32):
            v = self.rnd.getrandbits(32) if i < 8 else self.target() if i < 18 else self.rnd.getrandbits(12)
            self.group([uop(op='MOV', ccr_we=31 if i == 31 else 0, a_src=IMM, imm=v, d_v=1, d_reg=i, pc=self.pc)])
        # flags: X is defined by a first ADD
        self.group([uop(op='ADD', ccr_we=31, a_src=IMM, imm=1, b_src=REG, b_reg=self.dregs[0], d_v=1, d_reg=self.dregs[0], pc=self.pc)])
        for i in range(32 if self.mix else 0):
            self.wide(i, self.rnd.getrandbits(64))
        while n > 0:
            if self.rnd.random() < self.mix:
                us = self.units(False)
                if all(self.ok(u) for u in us):
                    for u in us[:-1]:
                        u['ilen'] = 0
                    for u in us:
                        self.group([u])
                    n -= len(us)
                continue
            q = self.rnd.random() if self.pipes > 1 else 1  # an ADDQ in slot 1, in slot 0, or a MOVEA there
            us = [self.addq(self.rnd.randrange(8, 16), q < 0.35) if 0.3 < q < 0.4 else self.pick()]
            if self.pipes > 1 and self.rnd.random() < 0.7:
                # the second as decoded behind the first, with registers as they are now (it depends on none that change)
                pc = self.pc
                self.pc += 2 * us[0]['ilen']
                b = self.addq(us[0]['base'] if us[0]['base_v'] and 7 < us[0]['base'] < 16 and self.rnd.random() < 0.5 else self.rnd.randrange(8, 16)) if q < 0.3 else self.pick()
                self.pc = pc
                if pairs(us[0], b):
                    us.append(b)
            if len(us) == 1:
                us[0]['aq'] = 0
            self.group(us)
            n -= len(us)

    def wide(self, i, v):
        for sub, x in ((LDH, v >> 32), (EXM, v & M32)):
            self.group([dict(unit('AM', cond=sub, target=words(i, 0, 0, 1), pc=self.pc, opw=0x4C00), a_src=IMM, imm=x)])

    # ------------------------------------------------------------ directed cases
    def late(self):
        """every kind of late result, then every kind of reader or writer behind it, 0 to 9 clocks later"""
        D0, D1, D2, A0, A1, r = 0, 1, 2, 8, 9, self.rnd
        P = lambda f=uop, **k: self.group([f(pc=self.pc, opw=0x4C00, **k)])
        am = lambda sub, w, **k: P(unit, name='AM', cond=sub, target=w, **k)
        def divl(*regs):                                    # about every second one overflows
            us = self.divl(*regs[:3], 0x70000001, regs[3], pc=self.pc, opw=0x4C00)
            for u in us:
                u['ilen'] = int(u is us[-1])
                self.group([u])
        makers = dict(
            shift=lambda: P(unit, name='LSL', ccr_we=31, a_src=IMM, imm=3, b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            rol=lambda: P(unit, name='ROL', ccr_we=15, a_src=IMM, imm=3, b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            rox=lambda: P(unit, name='ROXL', ccr_we=31, a_src=IMM, imm=3, b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            mul=lambda: P(unit, name='MUL', cond=1, ccr_we=15, a_src=REG, a_reg=D1, b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            div=lambda: P(unit, name='DIV', sz=1, ccr_we=15, a_src=IMM, imm=r.choice((0x7001, 0xF001)), b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            div_r=lambda: divl(D2, D0, 2, D0),
            div_q=lambda: divl(D0, D0, 3, r.choice((D2, 3))),
            am_d=lambda: am(EX1, words(D0, 9, 10, 17)),
            am_e=lambda: am(EX1, words(20, 9, 10, 17)),
            pmul=lambda: (am(BS1, words(20, 9, 10, 0x1B)), am(BS2, words(20, 9, 10, 0x1B))),
            st_r=lambda: am(STR, words(0, 20, 10, 4)))
        users = dict(
            a=lambda: P(op='ADD', ccr_we=31, a_src=REG, a_reg=D0, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            aw=lambda: P(op='MOV', a_src=REG, a_reg=D0, a_sxw=1, d_v=1, d_reg=A1),
            b=lambda: P(op='ADD', ccr_we=31, a_src=IMM, imm=1, b_src=REG, b_reg=D0, d_v=1, d_reg=D0),
            over=lambda: P(op='MOV', a_src=IMM, imm=7, d_v=1, d_reg=D0),
            base=lambda: P(op='EA', d_v=1, d_reg=A1, ag=1, base_v=1, base=D0, disp=4),
            idx=lambda: P(op='EA', d_v=1, d_reg=A1, ag=1, base_v=1, base=A0, idx_v=1, idx=D0, scale=2),
            store=lambda: P(op='MOV', a_src=REG, a_reg=D0, mem=2, disp=0x2000),
            upd=lambda: P(op='MOV', a_src=MEM, mem=1, base_v=1, base=A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4, d_v=1, d_reg=D2),
            scc=lambda: P(op='SCC', sz=0, cond=r.randrange(2, 16), b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            addx=lambda: P(op='ADDX', ccr_we=31, a_src=REG, a_reg=D1, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            abcd=lambda: P(unit, name='ABCD', sz=0, ccr_we=31, a_src=REG, a_reg=D1, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            rox=lambda: P(unit, name='ROXR', ccr_we=31, a_src=IMM, imm=2, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            sh0=lambda: P(unit, name='LSR', ccr_we=31, a_src=ZERO, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            spr=lambda: P(unit, name='SPR', sz=1, imm=0x21, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            btst=lambda: P(op='BTST', ccr_we=4, a_src=IMM, imm=5, b_src=REG, b_reg=D2),
            cmp=lambda: P(op='CMP', ccr_we=15, a_src=IMM, imm=5, b_src=REG, b_reg=D2),
            div=lambda: P(unit, name='DIV', sz=1, ccr_we=15, a_src=IMM, imm=77, b_src=REG, b_reg=D2, d_v=1, d_reg=D2),
            am_a=lambda: am(EX1, words(21, 20, 10, 16)),
            am_b=lambda: am(EX1, words(21, 10, 20, 16)),
            am_d=lambda: am(EX1, words(D0, D0, 11, 16)),
            am_w=lambda: am(EX1, words(20, 11, 12, 16)),
            sth=lambda: am(STH, words(0, 0, 20), disp=0x2010),
            stl=lambda: am(STL, words(0, 0, 20), disp=0x2014),
            sth_d=lambda: am(STH, words(0, 0, D0), disp=0x2018),
            stl_d=lambda: am(STL, words(0, 0, D0), disp=0x201C))
        if self.pipes > 1:                                  # the same in slot 1, or beside it
            U = lambda **k: uop(pc=self.pc, opw=0x4C00, ilen=1, **k)
            other = lambda **k: U(op='MOV', a_src=IMM, imm=r.getrandbits(32), d_v=1, d_reg=3, **k)
            def two(a, b):
                b['pc'] = (a['pc'] + 2) & M32
                assert pairs(a, b)
                self.group([a, b])
            users.update(
                a1=lambda: two(other(), U(op='ADD', ccr_we=31, a_src=REG, a_reg=D0, b_src=REG, b_reg=D2, d_v=1, d_reg=D2)),
                over1=lambda: two(other(ccr_we=15), U(op='MOV', a_src=IMM, imm=7, d_v=1, d_reg=D0)),
                base1=lambda: two(other(), U(op='BCC', upd_v=1, upd_reg=A1, ag=1, base_v=1, base=D0, disp=4)),
                upd1=lambda: two(other(), U(op='MOV', a_src=MEM, mem=1, base_v=1, base=A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4, d_v=1, d_reg=D2)),
                dbcc1=lambda: two(other(), U(op='DBCC', br=BR_COND, target=0x4000, sz=1, cond=r.randrange(2, 16), b_src=REG, b_reg=D2, d_v=1, d_reg=D2)),
                scc0=lambda: two(U(op='SCC', sz=0, cond=r.randrange(2, 16), b_src=REG, b_reg=D2, d_v=1, d_reg=D2), other(ccr_we=15)),
                x1=lambda: two(other(ccr_we=15), U(op='ADD', ccr_we=31, a_src=REG, a_reg=D1, b_src=REG, b_reg=D2, d_v=1, d_reg=D2)))
        P(op='MOV', a_src=IMM, imm=0x2100, d_v=1, d_reg=A0)
        for a in range(0x2000, 0x2400, 64):
            P(op='MOV', a_src=MEM, mem=1, disp=a, d_v=1, d_reg=D2)
        for i in range(32):
            self.wide(i, r.getrandbits(64))
        for m in makers.values():
            for u in users.values():
                for d in range(10):
                    P(op='MOV', a_src=IMM, imm=r.getrandbits(32), d_v=1, d_reg=D0)
                    P(op='ADD', ccr_we=31, a_src=IMM, imm=r.getrandbits(32), b_src=REG, b_reg=D1, d_v=1, d_reg=D1)
                    self.wide(20, r.getrandbits(64))
                    P(op='MOV', a_src=IMM, imm=0x2100, d_v=1, d_reg=A0)
                    for _ in range(7):
                        P(op='BCC')
                    m()
                    for _ in range(d):
                        P(op='BCC')
                    u()
                    P(op='SCC', sz=0, cond=r.randrange(2, 16), b_src=REG, b_reg=D2, d_v=1, d_reg=D2)
        # the clocks of a uop that blocks, of a reader behind it, and of one behind a late result: the same with one and two pipes
        for dt in (0, 1):
            for _ in range(7):
                P(op='BCC')
            self.group([unit('SPR', pc=self.pc, sz=1, imm=0x21, b_src=REG, b_reg=D2, d_v=1, d_reg=D2)], 2 * dt)
            self.group([uop(pc=self.pc, op='ADD', ccr_we=31, a_src=REG, a_reg=D2, b_src=REG, b_reg=D1, d_v=1, d_reg=D1)], 1)
            for u in (dict(a_src=REG, a_reg=5, b_src=REG, b_reg=D2, d_v=1, d_reg=D2), dict(a_src=REG, a_reg=D2, b_src=REG, b_reg=5, d_v=1, d_reg=5)):
                for _ in range(7):
                    P(op='BCC')
                P(unit, name='LSL', ccr_we=31, a_src=IMM, imm=3, b_src=REG, b_reg=5, d_v=1, d_reg=5)
                self.group([uop(pc=self.pc, op='ADD', **u)], dt)
                self.group([unit('LSL', pc=self.pc, ccr_we=31, a_src=IMM, imm=3, b_src=REG, b_reg=6, d_v=1, d_reg=6)], 2 * dt)
        if self.pipes > 1:                                  # flags of slot 1 behind late ones: nobody waits for those
            for _ in range(7):
                P(op='BCC')
            for dt in (0, 1):                               # (the commit port shows a wait only at the next late result)
                self.group([unit('MUL', pc=self.pc, cond=1, ccr_we=15, a_src=REG, a_reg=D1, b_src=REG, b_reg=5 + dt, d_v=1, d_reg=5 + dt)], dt)
                two(other(), U(op='ADD', ccr_we=31, a_src=IMM, imm=9, b_src=REG, b_reg=D2, d_v=1, d_reg=D2))
                self.group([U(op='SCC', sz=0, cond=4, b_src=REG, b_reg=4, d_v=1, d_reg=4)], 1)

    def directed(self):
        g, D0, D1, D2, A0, A1, A7 = self.group, 0, 1, 2, 8, 9, 15
        P = lambda **k: uop(pc=self.pc, **k)
        def reg(r, v, dt=0): g([P(op='MOV', a_src=IMM, imm=v, d_v=1, d_reg=r)], dt)
        def nop(n=1):
            for _ in range(n): g([P(op='BCC')])
        def st(r, a, sz=2, dt=0, **k): g([P(op='MOV', sz=sz, msz=sz, ccr_we=15, a_src=REG, a_reg=r, mem=2, disp=a, **k)], dt)
        def ld(r, a, sz=2, dt=0, **k): g([P(op='MOV', sz=sz, msz=sz, ccr_we=15, a_src=MEM, b_src=REG, b_reg=r, d_v=1, d_reg=r, mem=1, disp=a, **k)], dt)
        def add(s, d, dt=0): g([P(op='ADD', ccr_we=31, a_src=REG, a_reg=s, b_src=REG, b_reg=d, d_v=1, d_reg=d)], dt)
        for i in range(32): reg(i, 0x01010101 * i)
        add(D0, D1)
        L = 0x2000
        for a in range(L, L + 0x100, 64): ld(D0, a)          # these lines are in the cache from here on
        # loads after a store: every distance, every pair of sizes and offsets that meets
        nop(12)
        for dist in range(0, 7):
            for ss in (2, 1, 0):
                for ls in (2, 1, 0):
                    for off in (0, 1, 2, 3, 4, 8, -1):
                        reg(D1, self.rnd.getrandbits(32))
                        st(D1, L + 0x44, ss)
                        nop(dist)
                        ld(D2, L + 0x44 + off, ls, dt=1 if off == 0 and ss == ls else 0)
                        add(D2, D0, dt=1)
        # the same through load, operate, store on one place
        for _ in range(6):
            g([P(op='ADD', ccr_we=31, a_src=IMM, imm=3, b_src=MEM, mem=3, disp=L + 0x10)], dt=0)
        nop(12)
        # two stores to one place, then a load over both
        for d in range(5):
            st(D1, L + 0x20); st(D2, L + 0x22, 1); nop(d); ld(D0, L + 0x20)
            st(D1, L + 0x24, 1); st(D2, L + 0x24); nop(d); ld(D0, L + 0x26, 1)
        # a sign-extended word taken from a store that has not left EX
        for d in range(4):
            reg(D1, 0x1234ABCD); st(D1, L + 0x30, 1); nop(d)
            g([P(op='MOV', a_src=MEM, a_sxw=1, msz=1, mem=1, disp=L + 0x30, d_v=1, d_reg=A1)], dt=1); add(A1, D0, dt=1)
        # a result as an address: four clocks wait
        nop(12); reg(A0, L); nop(6)
        reg(A0, L + 8); ld(D0, 4, base_v=1, base=A0, dt=5)
        reg(D1, 4); ld(D0, L, idx_v=1, idx=D1, scale=1, idx_l=1, dt=5)
        reg(D1, 0x8004); nop(1); ld(D0, L + 0x7FFC, idx_v=1, idx=D1, dt=4)
        # address updates: none, at every distance, also into an operand
        for d in range(7):
            ld(D0, 0, base_v=1, base=A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4); nop(d)
            ld(D1, 0, base_v=1, base=A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4, dt=1); nop(d)
            add(A0, D0, dt=1)
            ld(D1, -4 & M32, base_v=1, base=A0, upd_v=1, upd_reg=A0, upd_amt=0xFC, dt=1); nop(d)
            ld(D1, -4 & M32, base_v=1, base=A0, upd_v=1, upd_reg=A0, upd_amt=0xFC, dt=1)
        # MOVEA.L (A0)+,A0: result and update meet in one register; the result wins
        reg(D1, L + 0x50); st(D1, L + 0x40); reg(A0, L + 0x40); nop(8)
        g([P(op='MOV', a_src=MEM, mem=1, base_v=1, base=A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4, d_v=1, d_reg=A0)])
        ld(D0, 0, base_v=1, base=A0, dt=5); nop(8); add(A0, D0)
        # EXG: either result as data in the next clock (both operands, a store, an update, another EXG), as an address: the first like a
        # result (dt 5), the second a clock later (it is in no bank of the front file and not in the result of EX)
        X = lambda s, d, dt=1: g([P(op='MOV', cond=12, a_src=REG, a_reg=s, b_src=REG, b_reg=d, d_v=1, d_reg=d, swp=1)], dt)
        for d in range(8):
            for x, y in ((A0, D1), (D1, A0), (A0, A1), (A0, A0)):
                for r in (x, y):
                    for u in range(7):
                        for q in (D0, D1, A0, A1): reg(q, L + 4 * q)
                        nop(8); X(x, y); nop(d)
                        late = max(1, (6 if r == x else 5) - d)
                        if x == y: late = 0                                  # (both ways: whichever, only the value counts)
                        if u == 0: add(r, D0, dt=1); add(x, y, dt=1)
                        if u == 1: add(D0, r, dt=1)
                        if u == 2: st(r, L + 0x48, dt=1); ld(D2, L + 0x48, dt=1)
                        if u == 3: ld(D0, 4, base_v=1, base=r, dt=late)
                        if u == 4: ld(D0, 4, idx_v=1, idx=r, idx_l=1, dt=late)
                        if u == 5: ld(D0, 0, base_v=1, base=r, pinc=1, upd_v=1, upd_reg=r, upd_amt=4, dt=late); add(r, D0, dt=1)
                        if u == 6: X(r, D0); X(D0, x); X(y, x); add(x, y, dt=1)
        # ... behind an update, a pair, a late result of either register; an update of either behind it
        for d in range(4):
            for r in (A0, D1):
                reg(A0, L); reg(D1, L + 0x40); nop(8)
                ld(D0, 0, base_v=1, base=r, pinc=1, upd_v=1, upd_reg=r, upd_amt=4); nop(d); X(A0, D1); ld(D0, 0, base_v=1, base=r); add(A0, D1)
                X(D1, A0); nop(d); g([P(op='BCC', base_v=1, base=r, upd_v=1, upd_reg=r, disp=4)]); ld(D0, 0, base_v=1, base=r); add(D1, A0)
                reg(5, L); reg(6, 0); nop(8)
                g([unit('LSL', pc=self.pc, ccr_we=31, a_src=IMM, imm=0, b_src=REG, b_reg=r, d_v=1, d_reg=r)]); nop(d); X(A0, D1); ld(D0, 0, base_v=1, base=D1); ld(D0, 0, base_v=1, base=A0)
                X(A0, 5); nop(d); X(5, A0); ld(D0, 0, base_v=1, base=5); ld(D0, 0, base_v=1, base=A0)
        # LEA behind an unfinished result for the same register, then its use
        reg(A0, 5); g([P(op='BCC', upd_v=1, upd_reg=A0, disp=L + 0x60)]); add(A0, D0, dt=1); nop(6); ld(D0, 0, base_v=1, base=A0)
        # flags to a branch in the next clock; a store behind a wrong prediction never reaches memory
        for v in (0, 1):
            for pr in (0, 1):
                g([P(op='CMP', ccr_we=15, a_src=IMM, imm=v, b_src=ZERO)])
                b = P(op='BCC', br=BR_COND, cond=7, target=self.pc + 0x100, pred=pr)
                t, tg = self.c.execute(b)
                red = bool(pr) != t
                self.pc = tg if t else self.pc + 2
                self.emit([b], redirect=red, target=self.pc if red else 0, dt=1)
                if red:
                    for k in range(8):
                        self.emit([P(op='MOV', a_src=REG, a_reg=D1, mem=2 + (k & 1), msz=2, b_src=MEM if k & 1 else ZERO, disp=L + 4 * k)], kind=1)
                    self.emit([P(op='MOV', a_src=MEM, mem=1, disp=NC + 0x40)], kind=1)
                for k in range(8): ld(D0, L + 4 * k)
        # over the end of a line, cached and not; the buffer full
        for base in (L + 0x40, 0x3040, NC + 0x40):
            for off in (-3, -2, -1):
                for sz in (2, 1):
                    ld(D0, base + off, sz); st(D1, base + off, sz); ld(D2, base + off, sz); ld(D2, base - 4); ld(D2, base)
                    g([P(op='ADD', sz=sz, msz=sz, ccr_we=31, a_src=IMM, imm=0x01020304, b_src=MEM, mem=3, disp=base + off)]); add(D2, D0)
                    ld(D2, base + off, sz)
        # from the cachable into the noncachable region: every noncachable byte is read once
        for off in (-3, -2, -1):
            ld(D0, NC + off); st(D1, NC + off); ld(D2, NC + off)
            g([P(op='ADD', ccr_we=31, a_src=IMM, imm=0x01020304, b_src=MEM, mem=3, disp=NC + off)]); ld(D2, NC + off)
        for k in range(16): st(D2, L + 4 * k)
        for k in range(16): ld(D0, L + 4 * k)
        for k in range(4): st(D2, NC + k, 0); ld(D0, NC + k, 0); ld(D1, NC, 2)
        nop(4)
        if self.pipes == 1:
            return
        # two slots: a pair every clock, each reading both results of the one before, straight and crossed
        A = lambda s, d, **k: P(op='ADD', a_src=REG, a_reg=s, b_src=REG, b_reg=d, d_v=1, d_reg=d, **k)
        for i in range(12):
            g([A(D0, D1, ccr_we=31), A(3, D2)] if i & 1 else [A(D1, D0), A(D2, 3, ccr_we=31)], 1)
            g([A(D1, D0), A(3, D2)] if i & 2 else [A(D2, D0), A(D1, 3)], 1)
        # an address from each slot; a store's data from each slot to the load behind it; a load beside an ALU uop
        reg(A0, L); nop(6)
        g([A(D0, D1), P(op='MOV', a_src=IMM, imm=L + 8, d_v=1, d_reg=A0)]); ld(D0, 0, base_v=1, base=A0, dt=5)
        M = lambda r, **k: P(op='MOV', a_src=MEM, d_v=1, d_reg=r, mem=1, disp=L + 0x44, **k)
        T = lambda r, **k: P(op='MOV', a_src=REG, a_reg=r, mem=2, disp=L + 0x44, **k)
        nop(6)
        for d in range(6):
            for x in ([T(D1), A(D2, 3)], [A(D2, 3), T(D1)]):
                for y in ([M(4), A(D2, 5)], [A(D2, 5), M(4)]):
                    g(x); nop(d); g(y, 1); g([A(4, D1), A(5, D2)], 1)
        # ADDQ to An beside an address, in either slot; then An as base, as index, updated, by the ALU, by the next ADDQ: the next group waits a clock
        reg(A1, L + 0x40); reg(D1, 0); nop(8)
        Q = lambda r, v: P(op='ADD', a_src=IMM, imm=v & M32, a_reg=r, b_src=REG, b_reg=r, d_v=1, d_reg=r, aq=1)
        I = lambda r, a, **k: P(op='MOV', a_src=MEM, d_v=1, d_reg=r, mem=1, base_v=1, base=a, **k)
        beside = [lambda: I(4, A1, pinc=1, upd_v=1, upd_reg=A1, upd_amt=4), lambda: P(op='BCC', base_v=1, base=A0, upd_v=1, upd_reg=A1), lambda: I(4, A0),
                  lambda: P(op='MOV', a_src=REG, a_reg=A0, mem=2, base_v=1, base=A0), lambda: A(D2, 3)]
        users = [lambda: I(5, A0), lambda: P(op='MOV', a_src=MEM, d_v=1, d_reg=5, mem=1, disp=0, idx_v=1, idx=A0, idx_l=1), lambda: I(5, A0, pinc=1, upd_v=1, upd_reg=A0, upd_amt=4),
                 lambda: A(A0, 5), lambda: [Q(A0, -4), A(D2, 6)], lambda: [A(D2, 6), Q(A0, 2)]]
        for q0 in (0, 1):
            for b in beside:
                for w, y in enumerate(users):
                    for d in range(8):
                        reg(A0, L); reg(A1, L + 0x40); nop(8)
                        x = [b(), Q(A0, 4)]
                        if q0:
                            x = [Q(A0, 4), b()]
                            if not pairs(*x): continue
                        g(x); nop(d); y1 = y(); g(y1 if isinstance(y1, list) else [y1], 2 if d == 0 and w != 3 else 1)
                        g([I(6, A0)]); g([A(4, D1), Q(A0, 4)]); g([Q(A0, 4), I(7, A1)]); g([I(6, A0)])
        for a in range(8, 16):                              # an update of a register that is no An, but has the number of one in its low bits
            for x in (a + 8, a + 16):
                reg(a, L); reg(x, L + 0x40); nop(8)
                g([I(4, x), Q(a, 4)]); g([I(5, x, pinc=1, upd_v=1, upd_reg=x, upd_amt=4)]); g([I(6, a)])


def main():
    seed, pipes, path = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
    g = Gen(seed, pipes, [], 'flat' in sys.argv[4:], 'odd' in sys.argv[4:])
    if seed == 0:
        g.directed()
        g.late()
    else:
        g.random_program(1500)
    longs = {a & ~3 for a in g.c.mem}
    g.out += ['M %x %x' % (a, g.c.load(a, 4)) for a in sorted(longs)] + ['N %x %x' % x for x in sorted(g.c.nc.items())]
    with open(path, 'w') as f:
        f.write('\n'.join(g.out) + '\n')


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Every operand of every kind of AMMX step (and of the integer code beside it), made by every kind of maker, 1 to 4 places in front; two operands of one step always have
makers of their own, at two different distances (T087).  Model, checks and failure numbers: gen_v128.py.

  gen_v128two.py set N K   > asm/t_v128_two<N>.s   part N of K of a choice: every step, pair of operands, both distances and kinds of makers (early, late, integer) once
  gen_v128two.py all N K   > build/x.s             part N of K of the whole product
  gen_v128two.py count                             how many cases that is
  settex, alltex, counttex                         the same for TEX and REX; passes at once on a core without them   > asm/t_v128_textwo.s
  set64, all64, count64                            the same with what a core without AMMX128 has: the 64-bit form and integer code (failure 7: memory)   > asm/t_path_two<N>.s

A case: fresh values in all registers concerned, so that an old one is seen; then, out of the cache, the makers with fillers between them, the step.  In one of three, each operand also has a maker in front of its maker.
Behind the step, in three of four: integer instructions without an operand in memory, which go beside it with PAIR_V=1; where a place and a register are free, their operand has a maker of its own, too.
"""
import os
import random
import re
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_v128 as G
from gen_v128 import BUF, CA, M32, M64, AM, ROW

AT = CA + BUF                                # the margin: 0 to 15 and 704 to 719 written by makers of an address, 16 to 47 values for the makers that load
ONES = 0x0001000100010001
# makers; the first letter of a kind: e early, l late (the AMMX multiplier, a load, a second result), i integer
VM = dict(logic='e', mul='l', mem='l', first='e', second='l', load='l', last='l', splat='e', pack='e', move='l')
EM = dict(por='e', pmull='l', load='l', list='l', start='l', last='l', pair1='e', pair2='l')
DM = dict(add='i', ld='i', muls='i', ror='i', **EM)
AM_ = dict(lea='i', ld='i', inc='i', vinc='l', list='l', move='l')
MAK = {'V': VM, 'D': DM, 'E': EM, 'A': AM_, 'X': DM, 'C': DM, 'CE': EM}      # X: an index, C: a count
if sys.argv[1:] and sys.argv[1].endswith('64'):
    EM = {m: EM[m] for m in ('por', 'pmull', 'load', 'pair1', 'pair2')}; DM = {m: k for m, k in DM.items() if m in EM or k == 'i'}; AM_ = dict(lea='i', ld='i', inc='i', einc='l')
    MAK = {'D': DM, 'E': EM, 'A': AM_, 'X': DM, 'N': DM}                     # N: the number of a register
    W64 = True
else: W64 = False
TEX = sys.argv[1:] and sys.argv[1].endswith('tex')
V = [8, 14, 20]                              # the operands' registers; a maker may write 3 below and 2 above
D = {'N': [2, 6], 'D': [2, 6], 'X': [2, 6], 'C': [2, 6], 'E': [10, 14], 'CE': [10, 14]}   # ... one below or above


class T(G.P):
    def __init__(self, what, seed):
        super().__init__(what, seed); self.hook = {}
        if TEX: G.probe(self, G.w12('TEX', 0x28, 0, 1, 2) + [0x8008 | 2 << 12 | 1], 11)
        self.start64() if W64 else self.start()
    def catch(self, f):
        """what f emits: (values and addresses, which go in front; the rest)"""
        o, self.o = self.o, []; f(); x, self.o = self.o, o
        p = [y for y in x if y.startswith(('\tlea\t($', '\tmove.l\t#')) or '; lea ($' in y]
        return p, [y for y in x if y not in p]
    def start64(self):
        self.p('lea\t(regs0).l,a0')
        for i in range(32): self.dcw([0xFE18 | (i >> 4) << 6, (i & 15) << 8 | 1], 'load (a0)+')
        self.R0 = [y for v in self.D for y in (v >> 32, v & M32)]
        for i in range(7): self.seta(i, self.A[i])
    def all(self):
        k = len(self.o); super().all()
        if W64: x = self.o[k + 1].split(','); self.o[k + 1] = '\tdc.l\t' + ','.join(x[1:4] + x[5:])      # (no V, no B)
    def seta(self, n, v): self.hook.pop(('a', n), super().seta)(n, v)
    def setd(self, n, v): self.hook.pop(('d', n), super().setd)(n, v)


def size(x):
    x = x.split(';')[0]
    if '\tdc.w' in x: return 2 * (x.count(',') + 1)
    return 6 if '.l\t#' in x or '$' in x else 4 if 'muls' in x or '\tlea' in x or ',d0.' in x else 2


def maker(g, t, m, n, i):
    """register n by maker m.  i: the operand (0, 1).  V: a function; the others: one that takes the value and returns (in front, the step)"""
    r, a = g.r, i
    if t == 'V':
        def move(): rr, g.r = g.r, R2(g.r, [a, 0]); g.move('VMOVE16', 'ind', 'reg', dv=n); g.r = rr
        return {'logic': lambda: g.op('VEOR', 'reg', 2, n, a=1), 'mul': lambda: g.op('VMULLW', 'reg', 2, n, a=1), 'mem': lambda: g.op('VSUB.W', 'ind', 2, n, an=a),
                'first': lambda: g.op('MERGEW', 'reg', 2, n, a=1), 'second': lambda: g.op('MERGEB', 'reg', 2, n - 1, a=1), 'load': lambda: g.list('VLOADM', 'ind', n, 1, an=a),
                'last': lambda: g.list('VLOADM', 'ind', n - 2, 3, an=a), 'splat': lambda: g.splat('SPLATW', 'reg', n, a=r.choice([4, 19])), 'pack': lambda: g.store('PACKUSWB', 'reg', 1, 2, a=n),
                'move': move if n < 16 else lambda: g.list('VLOADM', 'dis', n, 1, an=a)}[m]
    sl = 16 + 8 * (i + 2 * (t == 'A')); at, ptr = BUF + sl, AT + sl
    if t == 'A':
        def f(_, v, m=m):
            there = lambda k: AT <= v - k <= AT + G.BUFN - k                  # (not: a displacement out of the buffer; what TEX adds up)
            if m == 'einc' and not there(8) or m == 'inc' and TEX and not there(4): m = 'ld'
            if m in ('vinc', 'move') and not there(16): m = 'list'
            g.A[n] = v
            if m == 'lea': k = r.randrange(-200, 200); return ['\tlea\t($%08X).l,a%d' % (v - k & M32, n)], ['\tlea\t(%d,a%d),a%d' % (k, n, n)]
            if m in ('ld', 'list'):
                g.wr(at, v, 4); p = ['\tmove.l\t#$%08X,($%08X).l' % (v, ptr)]
                return p, ['\tmove.l\t($%08X).l,a%d' % (ptr, n)] if m == 'ld' else ['\tdc.w\t$FE39,$%04X,$%04X,$%04X\t; addrldm' % (n << 12 | 0x82, ptr >> 16, ptr & 0xFFFF)]
            if m == 'inc': return ['\tlea\t($%08X).l,a%d' % (v - 4, n)], ['\ttst.l\t(a%d)+' % n]
            if m == 'einc': g.D[21 + i] = g.rd(v - 8, 8); return ['\tlea\t($%08X).l,a%d' % (v - 8, n)], ['\tdc.w\t$%04X,$%04X\t; load (a%d)+,e%d' % (0xFE58 | n, 0x501 + 256 * i, n, 21 + i)]
            x = [4, 27][i]
            if m == 'vinc': g.V[x] = g.rd(v - 16, 16); return ['\tlea\t($%08X).l,a%d' % (v - 16, n)], ['\tdc.w\t$%04X,$%04X\t; vloadm (a%d)+,v%d' % (0xFE18 | (x >> 4) << 7 | n, (x & 15) << 12 | 0x43, n, x)]
            x = [0, 704][i]; g.wr(BUF + x, g.rd(v - 16, 16), 16); g.A[5 + i] = AT + x
            return ['\tlea\t($%08X).l,a%d' % (v - 16, n), '\tlea\t($%08X).l,a%d' % (AT + x, 5 + i)], ['\tdc.w\t$%04X,$5410+%d\t; vmove16 (a%d)+' % (0x0EC0 | 0x18 | n, 5 + i, n)]
        return f
    def f(_, v, m=m):
        """v: 64 bits; an integer maker leaves the upper half alone"""
        if m == 'muls' and TEX and t == 'X' and AM.sx(v & 0xFFFF, 16) & M32 != v & M32: m = 'ror'      # (the address is made for v)
        hi = g.D[n] & ~M32
        setd = lambda x: ['\tmove.l\t#$%08X,d%d' % (x & M32, n)]
        if MAK[t][m] == 'i' or m == 'list': g.D[n] = hi | v & M32
        else: g.D[n] = v
        if m == 'add': k = r.getrandbits(32) | 1; return setd(v - k), ['\tadd.l\t#$%08X,d%d' % (k, n)]
        if m == 'muls': v = AM.sx(v & 0xFFFF, 16); g.D[n] = hi | v & M32; return setd(v & 0xFFFF | r.getrandbits(16) << 16), ['\tmuls.w\t#1,d%d' % n]
        if m == 'ror': v &= M32; return setd(v << 5 | v >> 27), ['\tror.l\t#5,d%d' % n]
        c0, c1 = 24 + 2 * i, 25 + 2 * i                                     # registers with constants
        if m in ('ld', 'list', 'start', 'last', 'load'):
            if m == 'start': v = v << 32 & M64 | v >> 32                      # (the lower half belongs into register n)
            if m in ('ld', 'list'): g.wr(at, v & M32, 4)
            else: g.wr(at, v, 8)
            p = ['\tmove.l\t#$%08X,($%08X).l' % (x, ptr + 4 * j) for j, x in enumerate([v & M32] if m in ('ld', 'list') else [v >> 32, v & M32])]
            if m == 'ld': return p, ['\tmove.l\t($%08X).l,d%d' % (ptr, n)]
            if m == 'load': return p, ['\tdc.w\t$%04X,$%04X,$%04X,$%04X\t; load' % (0xFE39 | (n >> 4) << 6, (n & 15) << 8 | 1, ptr >> 16, ptr & 0xFFFF)]
            if m == 'start': g.D[n] = hi | v >> 32; g.D[n + 1] = g.D[n + 1] & ~M32 | v & M32
            if m == 'last': g.D[n - 1] = g.D[n - 1] & ~M32 | v >> 32; g.D[n] = hi | v & M32
            w = G.w12('DATALDM', 0x39, 0, n - (m == 'last'), m != 'list')
            return p, ['\tdc.w\t$%04X,$%04X,$%04X,$%04X\t; dataldm' % (*w, ptr >> 16, ptr & 0xFFFF)]
        o, g.o = g.o, []                                                    # c0, c1: the value and what leaves it as it is
        for c, x in ((c0, {'por': 0, 'pmull': ONES}.get(m, 0)), (c1, v)):
            g.p('move.l\t#$%08X,($%08X).l' % (x >> 32, ptr)); g.p('move.l\t#$%08X,($%08X).l' % (x & M32, ptr + 4)); g.wr(at, x, 8); g.D[c] = x
            g.dcw([0xFE79, (c & 15) << 8 | 1, ptr >> 16, ptr & 0xFFFF], 'load')
        p, g.o = g.o, o
        if m in ('por', 'pmull'): w = AM.enc(m, AM.rea(c1), c0, n)
        else: n0 = n & ~1; w = AM.enc('bflyw', AM.rea(c0), c1, n0); g.D[n0], g.D[n0 + 1] = AM.two('bflyw', g.D[c0], g.D[c1])
        return p, ['\tdc.w\t$%04X,$%04X\t; %s' % (*w, m)]
    return f


def steps(g):
    """name: the operands' kinds, the step with their registers"""
    r, z = g.r, 30
    memm = lambda: r.choice(['ind', 'inc', 'dec', 'dis'])
    def old(op, a, b, d): g.dcw(AM.enc(op, AM.rea(a), b, d), op); g.D[d] = AM.alu(op, g.D[a], g.D[b], g.D[d])
    def oldm(op, mode, an, b=0, d=0, **k):
        """b, d, memory"""
        e, ext, at, up = g.ea(mode, 8, an=an, **k); g.dcw(list(AM.enc(op, (e >> 3, e & 7, 0), b, d)) + ext, op)
        if op in AM.PACKS: g.wr(at, AM.pack(op, g.D[b], g.D[d]), 8)
        elif op in AM.STORES: g.wr(at, g.D[b], 8, AM.mask(op, g.D[b], g.D[d], d))
        else: g.D[d] = AM.alu(op, g.rd(at, 8), g.D[b], g.D[d])
        if up: g.A[up[0]] = up[1]
    def trans(a): a &= ~3; g.dcw(AM.enc('transhi', AM.rea(a), 0, 18), 'transhi'); g.D[18], g.D[19] = AM.two('transhi', g.D[a:a + 4])
    def minterm(a): a &= ~3; g.dcw(AM.enc('minterm', AM.rea(a), 0, 18), 'minterm'); g.D[18] = AM.minterm(g.D[a:a + 4])
    def vperm(a, b): n = r.getrandbits(32); g.dcw(AM.vperm(n, a, b, 18), 'vperm'); g.D[18] = AM.perm(n, g.D[a], g.D[b])
    def iadd(x, y): g.p('add.l\td%d,d%d' % (x, y)); g.D[y] = g.D[y] & ~M32 | (g.D[x] + g.D[y]) & M32
    def isto(x, an): e, ext, at, up = g.ea('ind', 4, an=an); g.p('move.l\td%d,(a%d)' % (x, an)); g.wr(at, g.D[x] & M32, 4)
    def ild(an, x):
        e, ext, at, up = g.ea('idx', 4, an=an, dx=x); g.dcw([0x2000 | e] + ext, 'move.l (a%d,d%d..),d0' % (an, x)); g.D[0] = g.D[0] & ~M32 | g.rd(at, 4)
    def moves(a, b, c=None):                                                 # two addresses, with a count or not
        names = ['VMOVE16C', 'VMOVE16C.WM'] if c is not None else ['VMOVE16', 'VMOVE8', 'VMOVE16.BM']
        rr, g.r = g.r, R2(g.r, [a, b - 3]); g.move(r.choice(names), 'ind' if c is not None else memm(), 'ind' if c is not None else r.choice(['ind', 'inc', 'dec']), cnt=c); g.r = rr
    def fromv(v, b, c=None):
        rr, g.r = g.r, R2(g.r, [0, b - 3]); g.move('VMOVE16C.BM' if c is not None else 'VMOVE16', 'reg', 'ind', v, cnt=c); g.r = rr
    S = {'alu': ('V V', lambda a, b: g.op(r.choice(['VADD.B', 'VEOR', 'VSUB.W']), 'reg', b, z, a=a)), 'mul': ('V V', lambda a, b: g.op(r.choice(['VMULHW', 'VMULA']), 'reg', b, z, a=a)),
         'bsel': ('V V V', lambda a, b, d: g.op('BSEL', 'reg', b, d, a=a)), 'pair': ('V V', lambda a, b: g.op('MERGEW', 'reg', b, z, a=a)), 'packreg': ('V V', lambda b, d: g.store('PACKPIX', 'reg', b, d, a=z)),
         'opmem': ('V A', lambda b, a: g.op(r.choice(['VSUB.B', 'VMULLW']), memm(), b, z, an=a)), 'opidx': ('V A X', lambda b, a, x: g.op('VSUB.B', 'idx', b, z, an=a, dx=x)),
         'bselmem': ('V V A', lambda b, d, a: g.op('BSEL', memm(), b, d, an=a)), 'pairmem': ('V A', lambda b, a: g.op('MERGEL', memm(), b, z, an=a)),
         'packmem': ('V V A', lambda b, d, a: g.store('PACKUSWB', memm(), b, d, an=a)), 'maskd': ('V D A', lambda b, d, a: g.store('STOREMASK', memm(), b, d, an=a)),
         'maske': ('V E A', lambda b, d, a: g.store('STOREMASK', memm(), b, d, an=a)), 'maskx': ('V D X', lambda b, d, x: g.store('STOREMASK', 'idx', b, d, an=3, dx=x)),
         'vstore': ('V A X', lambda b, a, x: g.list('VSTOREM', 'idx', b, 1, an=a, dx=x)), 'vstore2': ('V V A', lambda a, b, p: g.list('VSTOREM', memm(), a, b - a + 1, an=p)),
         'vload': ('A X', lambda a, x: g.list('VLOADM', 'idx', z, 2, an=a, dx=x)), 'vmove': ('V A', fromv), 'vmovec': ('V A C', fromv), 'vmovece': ('V A CE', fromv),
         'vmm': ('A A', moves), 'vmmc': ('A A C', moves), 'vmmce': ('A A CE', moves), 'splatd': ('D', lambda a: g.splat(r.choice(['SPLATB', 'SPLATW', 'SPLATL']), 'reg', z, a=a)),
         'splate': ('E', lambda a: g.splat(r.choice(['SPLATB', 'SPLATW', 'SPLATL']), 'reg', z, a=a)), 'splatmem': ('A X', lambda a, x: g.splat('SPLATL', 'idx', z, an=a, dx=x)),
         'dstm': ('D A', lambda d, a: g.list('DATASTM', memm(), d, 1, an=a)), 'dstm2': ('D D A', lambda d, e, a: g.list('DATASTM', memm(), d, e - d + 1, an=a)), 'estm2': ('E E A', lambda d, e, a: g.list('DATASTM', memm(), d, e - d + 1, an=a)),
         'astm': ('A A', lambda a, b: g.list('ADDRSTM', 'ind', a, 1, an=b)),
         'alud': ('D D', lambda a, b: old('psubw', a, b, 18)), 'alue': ('E E', lambda a, b: old('psubw', a, b, 18)), 'alude': ('D E', lambda a, b: old('peor', a, b, 18)), 'mul64': ('D E', lambda a, b: old('pmull', b, a, 18)),
         'mule': ('E E', lambda a, b: old('pmul88', b, a, 18)), 'bsele': ('E E', lambda b, d: old('bsel', 8, b, d)), 'bseld': ('D D', lambda b, d: old('bsel', 8, b, d)), 'transd': ('D', trans), 'transe': ('E', trans), 'minterm': ('E', minterm),
         'vperm': ('D E', vperm), 'stored': ('D A', lambda b, a: oldm('store', memm(), a, b)), 'storee': ('E A X', lambda b, a, x: oldm('store', 'idx', a, b, dx=x)), 'op64': ('D A X', lambda b, a, x: oldm('psubw', 'idx', a, b, 18, dx=x)),
         'storemd': ('D D A', lambda b, d, a: oldm('storem', memm(), a, b, d)), 'storeme': ('E E A', lambda b, d, a: oldm('storem', memm(), a, b, d)), 'storemx': ('D E A', lambda b, d, a: oldm('storem', memm(), a, b, d)),
         'packd': ('D D A', lambda b, d, a: oldm('pack3216', memm(), a, b, d)), 'packe': ('E D A', lambda b, d, a: oldm('packuswb', memm(), a, b, d)),
         'iadd': ('D D', iadd), 'isto': ('D A', isto), 'ild': ('A X', ild)}
    def pair64(op, a, b): g.dcw(AM.enc(op, AM.rea(a), b, 18), op); g.D[18], g.D[19] = AM.two(op, g.D[a], g.D[b])
    def loadi(n, a): e, ext, at, up = g.ea('idx', 8, an=a, dx=7); g.dcw(list(AM.enc('loadi', (e >> 3, e & 7, 0), 1, n)) + ext, 'loadi e18'); g.D[18] = g.rd(at, 8)
    def storei(n, b, a):
        e, ext, at, up = g.ea('ind', 8, an=a); g.dcw(list(AM.enc('storei', (e >> 3, e & 7, 0), n, 1)) + ext, 'storei %d' % b); g.wr(at, g.D[b], 8)
    if W64:
        S = {k: x for k, x in S.items() if not set(x[0]) & set('VC') and k not in ('splatd', 'splate', 'splatmem', 'vload', 'dstm', 'dstm2', 'estm2', 'astm', 'vmm')}
        S |= {'bflyw': ('D E', lambda a, b: pair64('bflyw', a, b)), 'bflyb': ('E E', lambda a, b: pair64('bflyb', b, a)), 'unpack': ('E', lambda a: pair64('unpack1632', a, 0)),
              'storec': ('E D A', lambda b, d, a: oldm('storec', memm(), a, b, d)), 'storeilm': ('D E A', lambda b, d, a: oldm('storeilm', memm(), a, b, d)),
              'storem3': ('E A', lambda b, a: oldm('storem3', memm(), a, b, r.randrange(3))), 'pmula': ('E D', lambda a, b: old('pmula', a, b, 18)), 'lslq': ('D E', lambda a, b: old('lslq', a, b, 18)),
              'mulmem': ('E A', lambda b, a: oldm('pmulh', memm(), a, b, 18)), 'bselmem': ('E E A', lambda b, d, a: oldm('bsel', memm(), a, b, d)),
              'loadi': ('N A', loadi), 'storei': ('N E A', storei)}
    if TEX:
        S = {'tex': ('A A A X', lambda a, x, y, m: g.tex(0, a, x, y, m, r.choice([0, 1, 18, 19]), r.randrange(2))), 'texe': ('A A A E', lambda a, x, y, m: g.tex(0, a, x, y, m, 0, r.randrange(2))),
             'rex': ('A A X D', lambda a, x, m, d: g.tex(1, a, x, 6, m, d, r.randrange(2))), 'rexe': ('A A X E', lambda a, x, m, d: g.tex(1, a, x, x, m, d, r.randrange(2)))}
    return {k: (a.split(), f) for k, (a, f) in S.items()}


class R2:
    """a random number generator whose first answers are given (move() draws its two address registers)"""
    def __init__(self, r, first): self.r, self.first = r, list(first)
    def randrange(self, *a): return self.first.pop(0) if self.first else self.r.randrange(*a)
    def __getattr__(self, n): return getattr(self.r, n)


def cases():
    S = {k: v[0] for k, v in steps(type('N', (), {'r': random.Random(0)})).items()}
    for s, ops in S.items():
        if len(ops) == 1:
            for m in MAK[ops[0]]:
                for i in range(1, 5): yield s, ((0, m, i),)
        for p in range(len(ops)):
            for q in range(p + 1, len(ops)):
                for m in MAK[ops[p]]:
                    for n in MAK[ops[q]]:
                        for i in range(1, 5):
                            for j in range(1, 5):
                                if i != j: yield s, ((p, m, i), (q, n, j))


def chosen():
    """those that bring something new: step, operand, maker; step, operand, distance; step, two operands, kinds of their makers, which one is nearer; kinds of two operands and of their makers, both distances"""
    S = {k: v[0] for k, v in steps(type('N', (), {'r': random.Random(0)})).items()}
    l = list(cases()); random.Random(1).shuffle(l); seen, out = set(), []
    for s, c in l:
        k = [(S[s][p], MAK[S[s][p]][m]) for p, m, i in c]
        new = {(s, p, m) for p, m, i in c} | {(s, p, i) for p, m, i in c} | {(s, c[0][0], c[-1][0], c[0][2] < c[-1][2], *k), (*k, *(i for p, m, i in c))}
        if new - seen: out.append((s, c)); seen |= new
    return out


def beside(g, x):
    """integer instructions behind the step; x: a data register"""
    k = g.r.randrange(4); lo = lambda n: g.D[n] & M32
    def add(y, v): g.D[y] = g.D[y] & ~M32 | (lo(y) + v) & M32
    if k == 0: g.p('add.l\td%d,d4' % x); add(4, lo(x))
    if k == 1: g.p('addq.l\t#4,a0'); g.A[0] += 4; g.p('add.l\td%d,d4' % x); add(4, lo(x))
    if k == 2: n = g.r.randrange(128); g.p('moveq\t#%d,d0' % n); g.D[0] = g.D[0] & ~M32 | n
    if k == 3:
        g.labels += 1; g.p('cmp.l\td%d,d4' % x); g.p('bhi.s\tn%d' % g.labels); g.p('addq.l\t#1,d4'); g.o.append('n%d:' % g.labels)
        if not lo(4) > lo(x): add(4, 1)


def case(g, S, s, c):
    r = g.r; ops, f = S[s]; n = {'V': 0, 'D': 0, 'A': 0}; regs = []
    mk = {p: (m, i) for p, m, i in c}
    twice, y0 = r.random() < .33, r.getrandbits(32)
    for k, t in enumerate(ops):                                              # registers: what a second result or the end of a list needs
        b = 'V' if t == 'V' else 'A' if t == 'A' else 'D'; i = n[b]; n[b] += 1
        m = mk.get(k, ('',))[0]
        regs.append((t, i, V[i] if b == 'V' else 2 + i if b == 'A' else D[t][i] + (m == 'pair2')))
    if s in ('vmove', 'vmovec', 'vmovece', 'vmm', 'vmmc', 'vmmce'): regs = [(t, i, 1 + 3 * i if s[:3] == 'vmm' and t == 'A' else 3 if t == 'A' else x) for t, i, x in regs]
    extra = r.random() < .75 and n['D'] < 2 and s != 'loadi'                 # (LOADI has an index in D7)
    if extra: free = r.choice([i for i in range(1, 5) if i not in {i for m, i in mk.values()}]); m = r.choice(list(DM)); mk[len(ops)] = (m, free); regs.append(('D', n['D'], D['D'][n['D']] + (m == 'pair2')))
    pre = []
    def new(f): o, g.o = g.o, []; f(); x, g.o = g.o, o; return x
    if W64:
        def fresh(): e, ext, at, up = g.ea('ind', 160, an=0); [(g.dcw([0xFE18 | (i >> 4) << 6, (i & 15) << 8 | 1], 'load (a0)+'), g.D.__setitem__(i, g.rd(at + 8 * i, 8))) for i in range(20)]; g.A[0] += 160
        pre += new(fresh)
    else: pre += new(lambda: g.list('VLOADM', 'ind', 1, 3, an=0)) + new(lambda: g.list('VLOADM', 'ind', 5, 18, an=0)) + new(lambda: g.list('DATALDM', 'ind', 0, 20, an=0))
    place = {0: []}; hooks = []
    used = {i for m, i in mk.values()}
    ms = sorted(((i, k, m) for k, (m, i) in mk.items()), reverse=True)
    def val(t):                                                              # where the step does not ask for a value of its own
        if t == 'N': return r.getrandbits(58) << 6 | (32 + regs[1][2] if s == 'storei' else 50)
        if t == 'C' or t == 'CE': return r.getrandbits(32) << 32 | r.choice([0, 1, 2, 5, 9, 15, 16, r.getrandbits(15)])
        return r.getrandbits(64)
    for k, (t, i, x) in enumerate(regs):
        if t == 'N' and k not in mk: pre += g.catch(lambda: g.setd(x, val(t)))[0]
    for pos in range(4, 0, -1):
        k = next((k for k in mk if mk[k][1] == pos), None)
        if k is None:
            if pos < max(used):
                def fill():
                    q = r.randrange(W64, 4)
                    if q == 0: x = r.randrange(24, 27); g.op('VADD.B', 'reg', x, x, a=x)
                    elif q == 1: g.p('add.l\td4,d4'); g.D[4] = g.D[4] & ~M32 | g.D[4] * 2 & M32
                    elif q == 2: g.dcw(AM.enc('paddb', AM.rea(20), 20, 20), 'paddb'); g.D[20] = AM.alu('paddb', g.D[20], g.D[20], 0)
                    else: g.p('nop')
                place[pos] = g.catch(fill)[1]
            else: place[pos] = []
            continue
        t, i, x = regs[k]; m = mk[k][0]; place[pos] = []
        h = maker(g, t, m, x, i)
        if t == 'V':
            if twice: y = r.choice(['logic', 'mul', 'first', 'second', 'splat', 'pack']); p, b = g.catch(maker(g, t, y, x, i)); pre += p; place[5] = place.get(5, []) + b
            p, b = g.catch(h); pre += p; place[pos] = b; continue
        def put(nn, v, pos=pos, h=h, t=t, x=x, i=i):
            p, b = h(nn, v & M32 | (r.getrandbits(32) << 32 if t != 'A' else 0)); pre.extend(p); place[pos] = b
        # a value that the step asks for: when it does
        if t == 'A' and s != 'astm' or t == 'X': g.hook['a' if t == 'A' else 'd', x] = put
        elif t == 'A': g.hook['a', x] = put; g.seta(x, AT + r.randrange(g.lo, g.hi - 16)) if i == 0 else None
        else:
            if twice and t == 'D' and m not in ('add', 'muls', 'ror'):         # (these start from what the register has)
                pre.append('\tmove.l\t#$%08X,d0' % y0); g.D[0] = g.D[0] & ~M32 | y0; place[5] = place.get(5, []) + ['\tmove.l\td0,d%d' % x]
            p, b = h(x, val(t)); pre += p; place[pos] = b
    p, b = g.catch(lambda: f(*(x for t, i, x in regs[:len(ops)]))); pre += p
    body = place.get(5, []) + place[4] + place[3] + place[2] + place[1]
    if r.random() < .75 and sum(map(size, body + b)) <= 56: b += new(lambda: beside(g, regs[-1][2] if extra else r.choice([4, 6])))
    assert sum(map(size, body + b)) <= 62 and not g.hook, (s, c)
    g.o += ['; %s %s' % (s, ' '.join('%d:%s-%d' % x for x in c))] + pre + g.warm() + body + b


def program(what, part, of):
    l = chosen() if what[:3] == 'set' else list(cases())
    if what[:3] == 'all': random.Random(2).shuffle(l)
    g = T('%s %d %d' % (what, part, of), 9000 + part); S = steps(g)
    for i, (s, c) in enumerate(l[part::of]):
        case(g, S, s, c)
        if i % 3 == 2 or os.environ.get('EACH'): g.all()
    g.all(); return g


if __name__ == '__main__':
    a = sys.argv[1:]
    if W64:
        i, j = G.HEAD.index('\tbtst\t#17'), G.HEAD.index('\tmove.l\t#$%08X,d0'); G.HEAD = G.HEAD[:i] + G.HEAD[j:]
        for x, y in (('\tdc.w\t$FE58,$0F45\t\t; vstorem v0-v31,(a0)+\n', '\tlea\t(512,a0),a0\n'), ('\tlea\t(SAV+796).l,a0\n\tdc.w\t$FE10,$8780\t\t; addrstm a8-a15,(a0)\n', ''),
                     ('\tmove.w\t#3,(tno).l\n\tlea\t(SAV).l,a0\n\tmove.w\t#128,d1\n\tbsr.s\tdig\n', '\tmove.w\t#4,(tno).l\n\tlea\t(SAV+512).l,a0\n'), ('\tmoveq\t#8,d1\n\tbsr.s\tdig\n', '')):
            assert x in G.SUBS, x; G.SUBS = G.SUBS.replace(x, y)
    if a[0][:5] == 'count': print(len(list(cases())), 'cases,', len(chosen()), 'in the set')
    else: program(a[0], int(a[1]), int(a[2])).write()

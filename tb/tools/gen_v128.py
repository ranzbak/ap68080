#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Programs for the 128-bit AMMX (T087).  They check themselves; the expected values come from the model below.

  gen_v128.py ops         > asm/t_v128_ops.s    corner values in every lane, all operations: a digest for each set of operands
  gen_v128.py ea          > asm/t_v128_ea.s     every instruction in every mode and register bank, d = a, d = b, pairs
  gen_v128.py lists       > asm/t_v128_lists.s  the lists in every mode, also with the base or the index in the list
  gen_v128.py regs        > asm/t_v128_regs.s   SPLAT and masks with every data register
  gen_v128.py tex         > asm/t_v128_tex.s    TEX and REX; passes at once on a core without them
  gen_v128.py move        > asm/t_v128_move.s   VMOVE8, VMOVE16 and the counted moves; passes at once on a core without them, as t_v128_cas does
  gen_v128.py haz         > asm/t_v128_haz.s    a result and its user 0 to 3 instructions apart, all kinds
  gen_v128.py trap        > asm/t_v128_trap.s   what must be line F or illegal, and changes nothing
  gen_v128.py cas         > asm/t_v128_cas.s    CAS, CAS2, CMP2, CHK2 beside the moves that share their words
  gen_v128.py add32       > asm/t_v128_add32.s  32-bit sums from 16-bit lanes; PACK in the 64- and the 128-bit form right behind each other
  gen_v128.py rand SEED   > build/x.s           random: everything above among integer code, FPU and 64-bit AMMX, with interrupts that also save the FPU
  gen_v128.py mix SEED    > build/x.s           two random programs, 64 and 128 bits, switched by interrupts (10: integer registers of the second)

Code that runs once comes out of a cold instruction cache, and the wait for it hides most distances between two instructions: each sequence that is about
distances has its line in the cache before it runs (warm), or runs in a loop.
Two operands of one instruction, each made by something else a few places in front (T087: STOREMask with an old mask): gen_v128two.py; not by chance.

The model is written from Apollo's pages (ApolloKnowledgeBase 3d0baf5) and plan/in-progress/T087-contract.md, not from ref/ or the RTL:
two models that agree are worth more than one that is shared.  Only the opcodes come from the one table, tools/v128.py.
Failure number: 1 a result, 2 CCR, 3 to 8 the state at the end of a block (V, E, D, A, B, memory), 9 a trap that is wrong, missing or not expected;
logged: the address behind the call that checks, and what differs; for 9 where a trap is due and its vector.
"""
import os
import struct
from fractions import Fraction
import random
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'tools'))
from v128 import V128, VMOVE
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_ammx as AM

ROW = {r[0]: r for r in V128}
M32, M64, M128 = (1 << 32) - 1, (1 << 64) - 1, (1 << 128) - 1
CA = 0x02000000
BUF, BUFN = 0xC0000, 768                     # what the instructions load and store, seen at CA; a margin of 64 bytes at both ends
LOW, LOWN = 0x7000, 640                       # abs.W


# ------------------------------------------------------------------- model
def by(v): return [(v >> (120 - 8 * i)) & 255 for i in range(16)]
def wo(v): return [(v >> (112 - 16 * i)) & 0xFFFF for i in range(8)]
def lo(v): return [(v >> (96 - 32 * i)) & M32 for i in range(4)]
def jo(l, w): return sum((x & ((1 << w) - 1)) << (w * (len(l) - 1 - i)) for i, x in enumerate(l))
def s(x, n): return x - (1 << n) if x >> (n - 1) & 1 else x


def b2(f): return lambda a, b, d: jo([f(x, y) for x, y in zip(by(a), by(b))], 8)
def w2(f): return lambda a, b, d: jo([f(x, y) for x, y in zip(wo(a), wo(b))], 16)


def mula(a, b, d):
    o = []
    for x, y in zip(lo(a), lo(b)):
        al = x >> 24
        p = [(y >> k & 255) if al == 255 else min(255, (x >> k & 255) + (al * (y >> k & 255) >> 8)) for k in (16, 8, 0)]
        o.append(p[0] << 16 | p[1] << 8 | p[2])
    return jo(o, 32)


def c2p(a, b, d): return jo([sum((x >> (7 - n) & 1) << (15 - i) for i, x in enumerate(by(a))) for n in range(8)], 16)
def p2c(a, b, d): return jo([sum((x >> (15 - i) & 1) << (7 - n) for n, x in enumerate(wo(a))) for i in range(16)], 8)


def merge(w):
    def f(a, b, d):
        n = 128 // w
        sp = lambda v: [(v >> (128 - w * (i + 1))) & ((1 << w) - 1) for i in range(n)]
        m = [x for p in zip(sp(b), sp(a)) for x in p]
        return jo(m[:n], w), jo(m[n:], w)
    return f


def unpackpix(a, b, d):
    def px(x):
        r, g, bl = x >> 11, x >> 5 & 63, x & 31
        return (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | bl << 3 | bl >> 2
    p = [px(x) for x in wo(a)]
    return jo([p[0], p[1], p[4], p[5]], 32), jo([p[2], p[3], p[6], p[7]], 32)


def packpix(b, d):
    B, D = lo(b), lo(d)
    return jo([(x >> 19 & 31) << 11 | (x >> 10 & 63) << 5 | x >> 3 & 31 for x in (D[0], D[1], B[0], B[1], D[2], D[3], B[2], B[3])], 16)


def packus(b, d): return jo([max(0, min(255, s(x, 16))) for x in wo(d) + wo(b)], 8)


F = {'AND': lambda a, b, d: a & b, 'OR': lambda a, b, d: a | b, 'EOR': lambda a, b, d: a ^ b, 'ANDN': lambda a, b, d: ~a & b & M128,
     'NOR': lambda a, b, d: ~(a | b) & M128, 'BSEL': lambda a, b, d: a & b | d & ~b & M128, 'C2P': c2p, 'P2C': p2c,
     'ADDB': b2(lambda x, y: x + y), 'ADDW': w2(lambda x, y: x + y), 'SUBB': b2(lambda x, y: y - x), 'SUBW': w2(lambda x, y: y - x),
     'ADDUSB': b2(lambda x, y: min(255, x + y)), 'ADDUSW': w2(lambda x, y: min(65535, x + y)),
     'SUBUSB': b2(lambda x, y: max(0, y - x)), 'SUBUSW': w2(lambda x, y: max(0, y - x)),
     'MUL88': w2(lambda x, y: s(x, 16) * s(y, 16) >> 8), 'MULHW': w2(lambda x, y: s(x, 16) * s(y, 16) >> 16),
     'MULLW': w2(lambda x, y: s(x, 16) * s(y, 16)), 'MULA': mula, 'AVGB': b2(lambda x, y: (x + y + 1) >> 1),
     'LSR1': lambda a, b, d: a >> 1, 'LSL1': lambda a, b, d: a << 1 & M128,
     'UNPACKPIX': unpackpix, 'UNPACKBUSW': lambda a, b, d: (jo(by(a)[:8], 16), jo(by(a)[8:], 16)),
     'MERGEB': merge(8), 'MERGEW': merge(16), 'MERGEL': merge(32),
     'PACKPIX': lambda a, b, d: packpix(b, d), 'PACKUSWB': lambda a, b, d: packus(b, d)}


def w12(name, ea6, a5, b, d):
    """the two words; ea6: mode and register"""
    _, c, fix, kind, op, n = ROW[name]
    if fix != 'b' and fix != '-':
        b = fix
    return [0xFE00 | a5 << 8 | (b >> 4) << 7 | (d >> 4) << 6 | ea6, (b & 15) << 12 | (d & 15) << 8 | c]


def digest(longs):
    d = 0
    for x in longs:
        d = ((d << 3 | d >> 29) + x) & M32
    return d


# ----------------------------------------------------------------- output
HEAD = """; SPDX-License-Identifier: GPL-2.0-or-later
; generated by tb/tools/gen_v128.py %s - do not edit
FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
IPLREG	equ	$F110
IRQIN	equ	$F148
OPTS	equ	$F2E8
STK	equ	$01006F00
RES	equ	$010D0000
SAV	equ	$010D0100
PTR	equ	$010D0800
	org	0
	dc.l	STK,start
	dcb.l	2,unexp
	dc.l	h_ill
	dcb.l	6,unexp
	dc.l	h_lf
	dcb.l	14,unexp
	dc.l	h_irq
	dcb.l	229,unexp
	org	$10000
start:	move.l	(OPTS).l,d0
	btst	#3,d0
	beq.l	pass
	move.l	#$0000C040,d1
	movec	d1,dtt1
	move.l	#.be,($8).w		; (the first read at $xF140 is a bus error, and this program lies there too)
	tst.w	($F140).l
	nop
.be:	lea	(STK).l,sp
	move.l	#unexp,($8).w
	btst	#17,d0			; the bench says that the form is there; if not, an instruction tells
	bne.s	.have
	move.l	#pass,($2C).w
	dc.w	$FE00,$0048
	move.l	#h_lf,($2C).w
.have:
	move.l	#$%08X,d0
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	lea	(buf0).l,a0
	lea	($%X).l,a1
	move.w	#%d-1,d1
.b:	move.l	(a0)+,(a1)+
	dbra	d1,.b
	lea	($%X).l,a1
	move.w	#%d-1,d1
.l:	move.l	(a0)+,(a1)+
	dbra	d1,.l
"""
TAIL = """pass:	move.w	#$2700,sr
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.l	(tpc).l,(LOGREG).l	; the trap that was expected: where, its vector (0 none)
	move.l	(tvec).l,(LOGREG).l
	moveq	#9,d7
fail:	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
; RES against what follows the call: its CCR (or -1), the number of long words, they themselves
chk:	move.w	ccr,(ccrs).l
	movem.l	d0/d1/a0/a1,-(sp)
	move.l	16(sp),a0
	move.w	(a0)+,d0
	bmi.s	.nc
	move.w	#2,(tno).l
	move.w	(ccrs).l,d1
	and.w	#$1F,d1
	cmp.w	d0,d1
	bne.s	bad
.nc:	move.w	#1,(tno).l
	lea	(RES).l,a1
	move.w	(a0)+,d1
	bra.s	.e
.c:	move.l	(a1)+,d0
	cmp.l	(a0)+,d0
	bne.s	bad
.e:	dbra	d1,.c
	move.l	a0,16(sp)
	movem.l	(sp)+,d0/d1/a0/a1
	rts
bad:	move.l	16(sp),(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	-(a0),(LOGREG).l
	move.w	(tno).l,d7
	bra.l	fail
"""


class P:
    def __init__(self, what, seed, dtt0=0x0200C020, low=0):
        self.r = random.Random(seed)
        self.what, self.dtt0 = what, dtt0
        r = self.r
        self.V = [self.val() for _ in range(32)]
        self.D = [r.getrandbits(64) for _ in range(32)]
        self.A = [BUF | CA] * 8 + [r.getrandbits(32) for _ in range(8)]       # (A7: not used)
        self.mem = {BUF: bytearray(r.randbytes(BUFN)), LOW: bytearray(r.randbytes(LOWN))}
        self.init = [bytes(self.mem[BUF]), bytes(self.mem[LOW])]
        self.o, self.n, self.pool, self.labels, self.lo, self.hi, self.px = [], 0, [], 0, 64, BUFN - 64, 'p'
        self.F = [0.0] * 8
        self.cc, self.was = None, -1                                          # flags to set before the next instruction; what chk expects

    def val(self):
        """corner values more often than others"""
        r = self.r
        k = r.randrange(6)
        if k == 0: return jo([r.choice([0, 1, 0x7F, 0x80, 0xFF, 0xFE]) for _ in range(16)], 8)
        if k == 1: return jo([r.choice([0, 1, 0x7FFF, 0x8000, 0xFFFF, 0xFF, 0x100, 0xFF00, 0xF81F]) for _ in range(8)], 16)
        if k == 2: return jo([r.choice([0, 255, 128, r.randrange(256)]) << 24 | r.getrandbits(24) for _ in range(4)], 32)
        return r.getrandbits(128)

    def p(self, x): self.o.append('\t' + x)
    def dcw(self, w, note=''):
        if self.cc is not None: self.p('move.w\t#%d,ccr' % self.cc); self.was, self.cc = self.cc, None      # (right in front of the instruction)
        self.p('dc.w\t' + ','.join(x if isinstance(x, str) else '$%04X' % (x & 0xFFFF) for x in w) + ('\t; ' + note if note else ''))

    # memory: addresses as the program has them
    def where(self, a):
        a &= 0xFFFFF
        b = BUF if a >= BUF else LOW
        return self.mem[b], a - b

    def rd(self, a, n):
        m, o = self.where(a); assert 0 <= o and o + n <= len(m), hex(a)
        return int.from_bytes(m[o:o + n], 'big')

    def wr(self, a, v, n, mask=None):
        m, o = self.where(a); assert 0 <= o and o + n <= len(m), hex(a)
        for i, x in enumerate(v.to_bytes(n, 'big')):
            if mask is None or mask[i]: m[o + i] = x

    def setd(self, n, v):
        self.p('move.l\t#$%08X,d%d' % (v & M32, n)); self.D[n] = self.D[n] & ~M32 | v & M32

    def seta(self, n, v):
        if n < 8: self.p('lea\t($%08X).l,a%d' % (v, n))
        else: self.p('dc.w\t$%04X,$%04X,$%04X\t; lea ($%08X).l,b%d' % (0x4179 | (n & 7) << 9, v >> 16, v & 0xFFFF, v, n & 7))
        self.A[n] = v

    # an operand in memory of n bytes: (mode and register, words behind the instruction, address, [A register, its new value])
    def ea(self, mode, n, an=None, off=None, step=None, dx=None):
        r = self.r
        an = r.randrange(6) if an is None else an
        off = r.randrange(self.lo, self.hi - n) if off is None else off
        at, step = CA + BUF + off, n if step is None else step
        if mode == 'abs.w':
            at = LOW + off % (LOWN - n); return 0x38, [at], at, None
        if mode == 'abs.l': return 0x39, [at >> 16, at], at, None
        if mode in ('pc', 'pcx', 'imm'):
            v = (r.getrandbits(8 * n) if n > 16 else self.val() >> (128 - 8 * n)) if mode != 'imm' else None
            self.labels += 1; l = '%s%d' % (self.px, self.labels)
            if mode == 'imm':
                v = self.r.getrandbits(16) * 0x0001000100010001 if r.random() < .5 else r.getrandbits(64)
                return 0x3C, [v >> 48, v >> 32 & 0xFFFF, v >> 16 & 0xFFFF, v & 0xFFFF], v << 64 | v, None
            self.pool.append((l, v, n))
            if mode == 'pc': return 0x3A, [l + '-*'], ('v', v), None
            x = r.randrange(8) if dx is None else dx
            k = r.randrange(0, 9); self.setd(x, k)
            return 0x3B, ['$%04X' % (x << 12 | 0x920), '%s-*+2-%d' % (l, k)], ('v', v), None      # bd.w, d.w * 1... no outer
        if mode == 'ind': self.seta(an, at); return 0x10 | an & 7, [], at, None
        if mode == 'inc': self.seta(an, at); return 0x18 | an & 7, [], at, (an, at + step)
        if mode == 'dec': self.seta(an, at + step); return 0x20 | an & 7, [], at, (an, at)
        if mode == 'dis': d = r.randrange(-300, 300); self.seta(an, at - d); return 0x28 | an & 7, [d & 0xFFFF], at, None
        x = r.randrange(8) if dx is None else dx
        if mode == 'idx':
            sc, l, d = r.randrange(4), r.randrange(2), r.randrange(-128, 128)
            k = r.randrange(-40, 40)
            self.setd(x, k & M32 if l else r.getrandbits(16) << 16 | k & 0xFFFF)
            self.seta(an, at - d - (k << sc)); return 0x30 | an & 7, [x << 12 | l << 11 | sc << 9 | d & 255], at, None
        assert mode == 'mi'                                                  # ([bd.w,An],Xn.l*s,od.w)
        sc, k, od = r.randrange(4), r.randrange(-40, 40), r.randrange(-500, 500)
        self.setd(x, k & M32); self.p('move.l\t#$%08X,(PTR).l' % (at - (k << sc) - od)); self.seta(an, 0x010D0800 - 20)
        return 0x30 | an & 7, [x << 12 | 1 << 11 | sc << 9 | 0x126, 20, od & 0xFFFF], at, None

    def warm(self):
        """what follows, to the end of the cache line, is in the instruction cache before it runs: else waiting for the code hides most distances"""
        self.labels += 1; l = '%s%dw' % (self.px, self.labels)
        return ['\tbra.s\t%sa' % l, l + 'b:'] + ['\tnop'] * 6 + ['\tbra.s\t%sc' % l, '\tcnop\t0,64', l + 'a:\tbra.s\t%sb' % l, l + 'c:']

    M64 = ['ind', 'inc', 'dec', 'dis', 'idx', 'abs.l']
    MEM = ['ind', 'inc', 'dec', 'dis', 'idx', 'mi', 'abs.w', 'abs.l']
    RDM = MEM + ['pc', 'pcx']

    def val_at(self, at, n): return at[1] if isinstance(at, tuple) else self.rd(at, n)

    # ---- the instructions; each returns the V registers it has written
    def op(self, name, mode, b, d, a=None, **k):
        """EA_B_D, EA_D, PAIR; mode 'reg': a"""
        _, c, fix, kind, op, n = ROW[name]
        if mode == 'reg': e, ext, x, up = a & 15, [], self.V[a], None
        else:
            e, ext, at, up = self.ea(mode, 16, **k)
            x = at if mode == 'imm' else self.val_at(at, 16)
        self.dcw(w12(name, e, (a >> 4) if mode == 'reg' else 0, b, d) + ext, '%s %s,%d,%d' % (name, a if mode == 'reg' else mode, b, d))
        v = F[op](x, self.V[b], self.V[d])
        if up: self.A[up[0]] = up[1]
        if kind == 'PAIR':
            self.V[d], self.V[d + 1] = v; return [d, d + 1]
        self.V[d] = v; return [d]

    def store(self, name, mode, b, d, a=None, mask=None, **k):
        """PACKUSWB, PACKPIX (d a V register), STOREMASK (d a data register)"""
        v = self.V[b] if name == 'STOREMASK' else F[ROW[name][4]](0, self.V[b], self.V[d])
        if mode == 'reg': e, ext, at, up = a & 15, [], None, None
        else: e, ext, at, up = self.ea(mode, 16, **k)
        self.dcw(w12(name, e, (a >> 4) if mode == 'reg' else 0, b, d) + ext, '%s %d,%d,%s' % (name, b, d, a if mode == 'reg' else mode))
        if mode == 'reg': self.V[a] = v; return [a]
        self.wr(at, v, 16, [self.D[d] >> (15 - i) & 1 for i in range(16)] if name == 'STOREMASK' else None)
        if up: self.A[up[0]] = up[1]
        return []

    def splat(self, name, mode, d, a=None, **k):
        n = ROW[name][5]
        if mode == 'reg': e, ext, v, up = a & 15, [], self.D[a] & ((1 << 8 * n) - 1), None
        else:
            e, ext, at, up = self.ea(mode, n, **k); v = self.val_at(at, n)
        self.dcw(w12(name, e, (a >> 4) if mode == 'reg' else 0, 0, d) + ext, '%s %s,%d' % (name, a if mode == 'reg' else mode, d))
        self.V[d] = jo([v] * (16 // n), 8 * n)
        if up: self.A[up[0]] = up[1]
        return [d]

    def list(self, name, mode, first, count, **k):
        """count registers"""
        _, c, fix, kind, op, sz = ROW[name]
        n = count * sz
        if kind == 'LIST_A' and k.get('an') is None and self.r.random() < .5: k['an'] = 8 + self.r.randrange(8)     # the base in B0-B7
        e, ext, at, up = self.ea(mode, n, **k)
        w = w12(name, e, k.get('an') is not None and k['an'] > 7 and mode[:3] not in ('abs', 'pc', 'pcx'), first, count - 1)
        if kind == 'LIST_A':                                                 # B, D and bit 6 make no difference
            w[0] |= self.r.choice([0, 0x40, 0x80, 0xC0]); w[1] |= self.r.choice([0, 0x40])
        self.dcw(w + ext, '%s %d+%d,%s' % (name, first, count, mode))
        R = {'LIST_V': self.V, 'LIST_D': self.D, 'LIST_A': self.A}[kind]
        if op == 'ST':
            self.wr(at, sum((R[first + i] & ((1 << 8 * sz) - 1)) << 8 * sz * (count - 1 - i) for i in range(count)), n)
        else:
            v = self.val_at(at, n)
            for i in range(count):
                x = v >> 8 * sz * (count - 1 - i) & ((1 << 8 * sz) - 1)
                R[first + i] = R[first + i] & ~M32 | x if kind == 'LIST_D' else x
        if up: self.A[up[0]] = up[1]
        return list(range(first, first + count)) if kind == 'LIST_V' else []

    def tex(self, rex, an, ax, ay, dm, dn, mode):
        r = self.r
        at = CA + BUF + r.randrange(self.lo, self.hi)
        x, y = r.randrange(-3000, 3000), r.choice([0, 1, -1, r.randrange(-100, 100), r.randrange(-30000, 30000)])
        if ax == ay: y = x
        if dm == dn or dm >= 8: w = self.D[dm] & M32                         # (what is there)
        else: w = r.choice([1, 16, 320, 0x10000, r.randrange(1 << 20), r.getrandbits(32)]); self.setd(dm, w)
        self.seta(ax, (x & 0xFFFF) << 16 | r.getrandbits(16))
        if ay != ax: self.seta(ay, (y & 0xFFFF) << 16 | r.getrandbits(16))
        self.seta(an, (at - x - y * w) & M32)
        self.dcw(w12('REX' if rex else 'TEX', (0x30 if mode else 0x28) | an, 0, dm, dn) + [0x8008 | ay << 12 | ax], 'rex' if rex else 'tex')
        if rex: self.wr(at, self.D[dn] & 255, 1)
        else: self.D[dn] = self.D[dn] & ~255 | self.rd(at, 1)
        return []

    def move(self, name, sm, dm, sv=0, dv=0, cnt=None, same=False, **k):
        """VMOVE8, VMOVE16 and the counted ones: sm, dm a mode or 'reg' (a V register)"""
        _, hi, lo2, n, mask = next(x for x in VMOVE if x[0] == name)
        sa = self.r.randrange(3); da = sa if same else 3 + self.r.randrange(3)
        eb, _, dst, du = (dv & 7, [], None, None) if dm == 'reg' else self.ea(dm, n, an=da)
        if same:                                                             # both addresses from the register as it is, which then has the destination's step, if that has one
            x = self.A[da]; d = self.r.randrange(-40, 40)
            ea, ext, src, su = {'ind': (0x10, [], x, None), 'inc': (0x18, [], x, (da, x + n)), 'dec': (0x20, [], x - n, (da, x - n)), 'dis': (0x28, [d & 0xFFFF], x + d, None)}[sm]
            ea |= da
        else: ea, ext, src, su = (sv & 7, [], None, None) if sm == 'reg' else self.ea(sm, n, an=sa)
        v = self.V[sv] if sm == 'reg' else self.rd(src, n)
        c = 16 if cnt is None else min(16, self.D[cnt] & M32)
        en = [i < c for i in range(n)]
        bb = v.to_bytes(n, 'big')
        if mask == 1: en = [e and bb[i] != 0 for i, e in enumerate(en)]
        if mask == 2: en = [e and bb[i & 14:(i & 14) + 2] != b'\xF8\x1F' for i, e in enumerate(en)]
        w = int(lo2.replace('c', '0'), 2) << 10
        if cnt is not None: w |= (cnt & 15) << 12 | (cnt >> 4) << 11
        self.dcw([hi << 6 | ea, w | (sv >> 3) << 8 | (dv >> 3) << 6 | eb] + ext, '%s %s,%s' % (name, sv if sm == 'reg' else sm, dv if dm == 'reg' else dm))
        if dm == 'reg': self.V[dv] = v                                     # (move16bm-wm.md: a register gets all 16 bytes)
        else: self.wr(dst, v, n, en)
        for u in (su, du):
            if u: self.A[u[0]] = u[1]
        return [dv] if dm == 'reg' else []

    def fint(self, n, v):
        self.p('fmove.l\t#%d,fp%d' % (v, n)); self.F[n] = float(v)

    def fst(self, mode, n):
        e, ext, at, up = self.ea(mode, 8)
        self.dcw([0xF200 | e, 0x7400 | n << 7] + ext, 'fmove.d fp%d,%s' % (n, mode)); self.wr(at, int.from_bytes(struct.pack('>d', self.F[n]), 'big'), 8)
        if up: self.A[up[0]] = up[1]

    def fp(self, modes):
        """FMOVE.D from and to memory, FADD, FSUB, FMUL where a double has the result exactly; F: what FP0-FP7 hold"""
        r = self.r; k, m, n = r.random(), r.randrange(8), r.randrange(8)
        if k < .4: return self.fst(r.choice(modes), n)
        if k < .75:
            e, ext, at, up = self.ea(r.choice(modes), 8); v = self.rd(at, 8)
            if 0 < v >> 52 & 0x7FF < 0x7FF:
                self.dcw([0xF200 | e, 0x5400 | n << 7] + ext, 'fmove.d ,fp%d' % n); self.F[n] = struct.unpack('>d', v.to_bytes(8, 'big'))[0]
                if up: self.A[up[0]] = up[1]
                return
        a, b = self.F[n], self.F[m]
        op, c, x = r.choice([('fadd', a + b, lambda p, q: p + q), ('fsub', a - b, lambda p, q: p - q), ('fmul', a * b, lambda p, q: p * q)])
        if 1e-300 < abs(c) < 1e300 and x(Fraction(a), Fraction(b)) == Fraction(c): self.p('%s.x\tfp%d,fp%d' % (op, m, n)); self.F[n] = c
        else: self.fint(n, r.randrange(-1000, 1000))

    def old(self):
        """an instruction of the 64-bit form on D0-D7, E0-E23 (gen_ammx.py's model)"""
        r = self.r
        R, T, PK = self.D, AM.TRANS, AM.PAIRS
        op = r.choice([x for x in AM.OPS if x not in AM.INDEX]) if r.random() < .7 else r.choice(['load', 'store', 'bsel', 'paddw', 'pmul88', *AM.PACKS, *T, *PK])
        st, b, d = op in AM.STORES + AM.PACKS, r.randrange(32), r.randrange(32)
        if r.random() < .05:
            a, n = r.randrange(32), r.getrandbits(32); self.dcw(AM.vperm(n, a, b, d), 'vperm'); R[d] = AM.perm(n, R[a], R[b]); return
        if op in T + PK: d &= ~1
        if op in T + ('unpack1632', 'minterm', 'load', 'c2p'): b = 0
        if op == 'store': d = 0
        if op == 'storem3': d &= 15
        at = up = None; ext = []
        if op in T + ('minterm',): a = r.randrange(8) * 4; e = AM.rea(a)
        elif r.random() < .5: a = r.randrange(32); e = AM.rea(a)
        else:
            x, ext, at, up = self.ea(r.choice(self.M64), 8); e = (x >> 3, x & 7, 0)
        self.dcw(list(AM.enc(op, e, b, d)) + ext, '%s %d,%d' % (op, b, d))
        if op in AM.PACKS or (st and at is None):
            v = AM.pack(op, R[b], R[d]) if op in AM.PACKS else R[b]
            if at is None: R[a] = v
            else: self.wr(at, v, 8)
        elif op in T: R[d], R[d + 1] = AM.two(op, R[a:a + 4])
        elif op == 'minterm': R[d] = AM.minterm(R[a:a + 4])
        elif st: self.wr(at, R[b], 8, AM.mask(op, R[b], R[d], d))
        else:
            v = R[a] if at is None else self.rd(at, 8)
            if op in PK: R[d], R[d + 1] = AM.two(op, v, R[b])
            else: R[d] = AM.alu(op, v, R[b], R[d])
        if up: self.A[up[0]] = up[1]

    # ---- checks
    def chk(self, regs):
        """these V registers, by VSTOREM"""
        for i, x in enumerate(regs):
            self.dcw([0xFE00 | (x >> 4) << 7 | 0x39, (x & 15) << 12 | 0x45, 0x010D, 16 * i])
        self.p('bsr.l\tchk'); self.p('dc.w\t%d,%d' % (self.was, 4 * len(regs))); self.was = -1
        for x in regs: self.p('dc.l\t' + ','.join('$%08X' % y for y in lo(self.V[x])))
        self.flush()

    def chkmem(self, at, n=32):
        """the bytes around at in the buffer"""
        o = max(0, min(BUFN - n, (at & 0xFFFFF) - BUF - (n - 16) // 2)) & ~3
        self.p('move.l\td0,-(sp)')
        for i in range(0, n, 4): self.p('move.l\t($%08X).l,(RES+%d).l' % (CA + BUF + o + i, i))
        self.p('move.l\t(sp)+,d0'); self.p('bsr.l\tchk'); self.p('dc.w\t-1,%d' % (n // 4))
        for i in range(0, n, 16): self.p('dc.l\t' + ','.join('$%08X' % self.rd(CA + BUF + o + i + 4 * j, 4) for j in range(4)))

    def all(self):
        L = lambda b: [int.from_bytes(b[i:i + 4], 'big') for i in range(0, len(b), 4)]
        q = lambda R: [y for x in R for y in (x >> 32, x & M32)]
        self.p('bsr.l\tall')
        self.p('dc.l\t' + ','.join('$%08X' % digest(x) for x in ([y for v in self.V for y in lo(v)], q(self.D[8:]), q(self.D[:8]), self.A[:7], self.A[8:], L(self.mem[BUF]) + L(self.mem[LOW]))))
        self.flush()

    def start(self):
        """every register"""
        self.p('lea\t(regs0).l,a0')
        self.dcw([0xFE58, 0x0F43], 'vloadm (a0)+,v0-v31')
        for i in range(32): self.dcw([0xFE18 | (i >> 4) << 6, (i & 15) << 8 | 1], 'load (a0)+')
        self.dcw([0xFE18, 0x8782], 'addrldm (a0)+,a8-a15')
        self.R0 = [y for v in self.V for y in lo(v)] + [y for v in self.D for y in (v >> 32, v & M32)] + self.A[8:]
        for i in range(7): self.seta(i, self.A[i])

    def pools(self):
        for l, v, n in self.pool:
            self.o.append('\tcnop\t0,2\n%s:\tdc.b\t%s' % (l, ','.join('$%02X' % x for x in v.to_bytes(n, 'big'))))
        self.pool = []; self.o.append('\tcnop\t0,2')

    def flush(self):
        """the constants within reach of their instructions"""
        if len(self.pool) < 8: return
        self.labels += 1; l = 'k%d' % self.labels
        self.p('bra.w\t' + l); self.pools(); self.o.append(l + ':')

    def data(self, l):
        for i in range(0, len(l), 8): self.p('dc.l\t' + ','.join('$%08X' % x for x in l[i:i + 8]))

    def write(self, body_end='\tbra.l\tpass\n'):
        L = lambda b: [int.from_bytes(b[i:i + 4], 'big') for i in range(0, len(b), 4)]
        print(HEAD % (self.what, self.dtt0, BUF, BUFN // 4, LOW, LOWN // 4), end='')
        print('\n'.join(self.o)); print(body_end, end=''); print(SUBS, end='')
        self.o = []; self.pools(); self.o.append('\tcnop\t0,16\nregs0:'); self.data(self.R0); self.o.append('buf0:'); self.data(L(self.init[0]) + L(self.init[1]))
        print('\n'.join(self.o))


SUBS = TAIL + """; everything, against the digests that follow the call
all:	movem.l	d0-d2/a0-a2,-(sp)
	lea	(SAV).l,a0
	dc.w	$FE58,$0F45		; vstorem v0-v31,(a0)+
""" + ''.join('\tdc.w\t$%04X,$%04X\n' % (0xFE18 | (i >> 4) << 7, (i & 15) << 12 | 4) for i in list(range(8, 32)) + list(range(8))) + """	movem.l	12(sp),a0/a1
	move.l	20(sp),a2
	movem.l	a0-a6,(SAV+768).l
	lea	(SAV+796).l,a0
	dc.w	$FE10,$8780		; addrstm a8-a15,(a0)
	move.l	24(sp),a1
	move.w	#3,(tno).l
	lea	(SAV).l,a0
	move.w	#128,d1
	bsr.s	dig
	moveq	#48,d1
	bsr.s	dig
	moveq	#16,d1
	bsr.s	dig
	moveq	#7,d1
	bsr.s	dig
	moveq	#8,d1
	bsr.s	dig
	lea	($%08X).l,a0
	move.w	#%d,d1
	moveq	#0,d0
	bsr.s	dig1
	lea	($%08X).l,a0
	move.w	#%d,d1
	bsr.s	dig1
	bsr.s	dig2
	move.l	a1,24(sp)
	movem.l	(sp)+,d0-d2/a0-a2
	rts
dig:	moveq	#0,d0
	bsr.s	dig1
dig2:	cmp.l	(a1)+,d0
	bne.s	.b
	addq.w	#1,(tno).l
	rts
.b:	move.l	a1,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.w	(tno).l,d7
	bra.l	fail
dig1:	subq.w	#1,d1
.d:	rol.l	#3,d0
	add.l	(a0)+,d0
	dbra	d1,.d
	rts
; an interrupt: it uses V and E registers of its own
h_irq:	move.w	#0,(IPLREG).l
	dc.w	$FE27,$7145		; vstorem v7-v8,-(a7)
	dc.w	$FE27,$F004		; store d15,-(a7)
	dc.w	$FE07,$884A		; veor v7,v8,v8
	dc.w	$FE08,$8750		; vadd.b v8,v8,v7
	dc.w	$FE0F,$FF1B		; pmull e7,e7,e7
	dc.w	$FE1F,$0F01		; load (a7)+,d15
	dc.w	$FE1F,$7143		; vloadm (a7)+,v7-v8
	not.w	(fsv).l			; every other time the FPU, too
	beq.s	.x
	fsave	-(sp)
	fmovem.x fp0-fp7,-(sp)
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	fmove.l	#7,fp3
	fmul.x	fp3,fp3
	fmove.d	fp3,-(sp)
	fmove.d	(sp)+,fp4
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
	frestore (sp)+
.x:	rte
fsv:	dc.w	0
; line F (11), illegal (4): at the address that is expected, and go on behind it
h_lf:	move.l	#$B,(-4,sp)
	bra.s	h_tr
h_ill:	move.l	#4,(-4,sp)
h_tr:	subq.l	#4,sp
	move.l	d0,-(sp)
	move.l	(tvec).l,d0
	cmp.l	4(sp),d0
	bne.l	unexp
	move.l	(tpc).l,d0
	cmp.l	10(sp),d0
	bne.l	unexp
	move.l	(tnext).l,10(sp)
	clr.l	(tvec).l
	move.l	(sp)+,d0
	addq.l	#4,sp
	rte
	cnop	0,4
tvec:	dc.l	0
tpc:	dc.l	0
tnext:	dc.l	0
ccrs:	dc.w	0
tno:	dc.w	0
	cnop	0,4
""" % (CA + BUF, BUFN // 4, LOW, LOWN // 4)


# --------------------------------------------------------------- programs
NOPAIR = [r[0] for r in V128 if r[3] in ('EA_B_D', 'EA_D')]
PAIR = [r[0] for r in V128 if r[3] == 'PAIR']
LANEOPS = NOPAIR + PAIR


def t_ops():
    """for each operation a loop over the same operands"""
    g = P('ops', 1)
    r = g.r
    C8, C16 = [0, 1, 0x7F, 0x80, 0xFE, 0xFF], [0, 1, 0x7FFF, 0x8000, 0xFFFF, 0xFF, 0x100, 0xFFFE]
    S = []
    p8, p16 = [(x, y) for x in C8 for y in C8], [(x, y) for x in C16 for y in C16]
    r.shuffle(p8); r.shuffle(p16)
    for i in range(36): S.append(tuple(jo([p8[(i + 7 * l) % 36][k] for l in range(16)], 8) for k in (0, 1)))      # every lane sees every pair
    for i in range(64): S.append(tuple(jo([p16[(i + 9 * l) % 64][k] for l in range(8)], 16) for k in (0, 1)))
    for i in range(128): S.append((1 << i, M128 ^ 1 << (127 - i) if i & 1 else r.getrandbits(128)))
    while len(S) < 256: S.append((g.val(), g.val()))
    S = [(a, b, r.getrandbits(128)) for a, b in S]
    g.start()
    names, exs = LANEOPS + ['PACKUSWB', 'PACKPIX'], []
    for t, n in enumerate(names):
        _, c, fix, kind, op, _ = ROW[n]
        g.p('lea\t(opnd).l,a0'); g.p('lea\t(x%d).l,a4' % t); g.p('move.w\t#%d-1,d2' % len(S))
        g.o.append('l%d:' % t)
        g.dcw([0xFE18, 0x2243], 'a, b, d: v2-v4')
        if kind == 'STORE':
            g.p('lea\t(RES).l,a1'); g.dcw(w12(n, 0x11, 0, 3, 4), n); g.p('moveq\t#3,d1')
        else:
            # by turns from the register and from memory: the operand once more at -48(a0)
            g.p('btst\t#0,d2'); g.p('beq.s\tm%d' % t)
            g.dcw(w12(n, 2, 0, 3, 4), n); g.p('bra.s\tn%d' % t)
            g.o.append('m%d:' % t); g.dcw(w12(n, 0x28, 0, 3, 4) + [-48], n + ' -48(a0)')
            g.o.append('n%d:' % t); g.p('lea\t(RES).l,a1'); g.dcw([0xFE11, 0x4145], 'v4-v5'); g.p('moveq\t#%d,d1' % (7 if kind == 'PAIR' else 3))
        g.p('moveq\t#0,d0'); g.o.append('.d:\trol.l\t#3,d0\n\tadd.l\t(a1)+,d0\n\tdbra\td1,.d\n\tmove.l\t(a4)+,d3\n\tcmp.l\td3,d0\n\tbeq.s\t.ok')
        g.p('move.l\t#%d,(LOGREG).l' % c); g.p('move.l\td2,(LOGREG).l'); g.p('moveq\t#1,d7'); g.p('bra.l\tfail'); g.o.append('.ok:\tdbra\td2,l%d' % t)
        ex = []
        for a, b, d in S:
            v = F[op](a, b, d)
            ex.append(digest(lo(v[0]) + lo(v[1]) if kind == 'PAIR' else lo(v)))
        exs.append(ex)
    g.p('bra.l\tpass'); g.o.append('\tcnop\t0,16\nopnd:')
    for x in S: g.data([y for v in x for y in lo(v)])
    for t, ex in enumerate(exs): g.o.append('x%d:' % t); g.data(ex)
    return g


def regs3(r, k, pair):
    """register numbers: case k: any, d = a, d = b, a = b, all one; a pair also: d + 1 = a, d + 1 = b, odd d"""
    top = 31 if pair else 32
    a, b, d = r.randrange(32), r.randrange(32), r.randrange(top)
    k %= 8 if pair else 5
    if k == 1: a = d
    if k == 2: b = d
    if k == 3: a = b
    if k == 4: a = b = d
    if k == 5: a = d + 1
    if k == 6: b = d + 1
    if k == 7: d |= 1; d = min(d, 29)
    return a, b, d


def t_ea():
    g = P('ea', 2); r = g.r
    g.start(); n = 0
    for name in LANEOPS + ['PACKUSWB', 'PACKPIX']:
        g.was = -1
        pair = ROW[name][3] == 'PAIR'; st = ROW[name][3] == 'STORE'
        for bank in range(4):                                                # every bank of a, b and d
            for turn in range(3):
                a, b, d = regs3(r, n, pair); n += 1
                if turn == 0: a = bank * 8 + r.randrange(8)
                if turn == 1: b = (bank ^ 1) * 8 + r.randrange(8)
                if turn == 2: d = min((bank ^ 2) * 8 + r.randrange(8), 30)
                if n & 1: g.cc = r.randrange(32)
                w = g.store(name, 'reg', b, d, a=a) if st else g.op(name, 'reg', b, d, a=a)
                g.chk(w)
        for mode in P.MEM if st else P.RDM + ['imm']:
            _, b, d = regs3(r, n, pair); n += 1
            if st:
                g.store(name, mode, b, d); g.all()
            else:
                if n & 1: g.cc = r.randrange(32)
                g.chk(g.op(name, mode, b, d))
        g.list('VLOADM', 'ind', r.randrange(0, 20), 12); g.all()
    return g


def t_lists():
    g = P('lists', 3); r = g.r
    g.start(); n = 0
    def every(name, kind, top, counts):
        for mode in (P.RDM if ROW[name][4] == 'LD' else P.MEM):
            for cnt in counts:
                for first in {0, top - cnt, r.randrange(top - cnt + 1)}:
                    if kind == 'A' and first <= 7 < first + cnt and ROW[name][4] == 'LD': continue       # (A7 is the stack)
                    if kind == 'A' and ROW[name][4] == 'ST' and first <= 7 < first + cnt: continue        # (its value is not in the model)
                    if kind == 'A' and ROW[name][4] == 'LD' and first < 7:
                        # the base in the list, and not: the address first, (An)+ and -(An) win
                        g.list(name, mode, first, cnt, an=first + r.randrange(cnt) if r.random() < .6 and first + cnt <= 6 else None)
                    else: g.list(name, mode, first, cnt)
                    g.all()
    every('VLOADM', 'V', 32, [1, 2, 7, 32]); every('VSTOREM', 'V', 32, [1, 3, 32])
    every('DATALDM', 'D', 32, [1, 2, 5, 16]); every('DATASTM', 'D', 32, [1, 9, 32])
    every('ADDRLDM', 'A', 16, [1, 3, 7]); every('ADDRSTM', 'A', 16, [1, 2, 7])
    return g


def t_regs():
    g = P('regs', 7); r = g.r
    g.start()
    for x in ('SPLATB', 'SPLATW', 'SPLATL'):
        for a in range(32): g.cc = a; g.chk(g.splat(x, 'reg', r.randrange(32), a=a))
        for mode in P.RDM: g.chk(g.splat(x, mode, r.randrange(32)))
        g.all()
    for d in range(32):                                                      # the mask in each data register
        g.store('STOREMASK', P.MEM[d % 8], r.randrange(32), d); g.all()
    for m in [0, 0xFFFF, 0x8000, 1, 0xA53C, 0x00FF, 0xFF00, 0x0180, 0x7FFE]:
        g.setd(3, m | 0xFFFF0000); g.store('STOREMASK', 'inc', r.randrange(32), 3); g.all()
    return g


def holes(g):
    """bytes of 0 and words of F81F in some V registers and in the buffer"""
    r = g.r
    for _ in range(2):
        o = r.randrange(0, BUFN // 4) * 4
        v = r.choice([0xF81FF81F, 0xF81F1234, 0x1234F81F, 0x00FF0011, 0x12003400, 0])
        g.p('move.l\t#$%08X,($%08X).l' % (v, CA + BUF + o)); g.wr(CA + BUF + o, v, 4)
    g.list('VLOADM', 'ind', r.randrange(28), 4, off=max(64, min(o - 24, BUFN - 128)))


def t_add32():
    """32-bit additions from 16-bit lanes: high halves ah, bh, low halves al, bl; three MERGEW of a pair split 8 long words into halves"""
    g = P('add32', 4); r = g.r; g.start()
    E = [0, 1, 2, 0x7FFF, 0x8000, 0xFFFE, 0xFFFF]
    X = [h << 16 | l for h in E for l in E] + [r.getrandbits(32) for _ in range(31)]
    r.shuffle(X)
    for t in range(40):
        a = [r.choice(X) for _ in range(8)]; b = [X[(8 * t + i) % 80] for i in range(8)]
        k = 64 + (t * 37) % 600
        for i, v in enumerate(a + b): g.p('move.l\t#$%08X,($%08X).l' % (v, CA + BUF + k + 4 * i)); g.wr(CA + BUF + k + 4 * i, v, 4)
        g.list('VLOADM', 'ind', 10, 4, off=k)                               # v10:v11 a, v12:v13 b
        for x in (10, 12):
            for _ in range(3): g.op('MERGEW', 'reg', x, x, a=x + 1)
            assert g.V[x] == jo([v >> 16 for v in (a if x == 10 else b)], 16) and g.V[x + 1] == jo([v & 0xFFFF for v in (a if x == 10 else b)], 16)
        g.op('VNOR', 'reg', 20, 20, a=20); g.op('VEOR', 'reg', 21, 21, a=21); g.op('VNOR', 'reg', 21, 21, a=21)      # all ones
        g.op('VEOR', 'reg', 22, 22, a=22); g.op('VSUB.W', 'reg', 22, 22, a=21)                                        # 1 = 0 - FFFF
        g.op('VADD.W', 'reg', 11, 1, a=13)          # lo
        g.op('VSUBUS.W', 'reg', 11, 2, a=1)         # x = al - lo
        g.op('VSUBUS.W', 'reg', 2, 3, a=22)         # u = x - 1
        g.op('VADD.W', 'reg', 10, 0, a=12); g.op('VADD.W', 'reg', 0, 0, a=2); g.op('VSUB.W', 'reg', 0, 0, a=3)
        assert jo([(x + y) & M32 for x, y in zip(a, b)], 32) == jo([h << 16 | l for h, l in zip(wo(g.V[0]), wo(g.V[1]))], 32)
        g.op('MERGEW', 'reg', 0, 4, a=1)            # the sums again as long words
        g.chk([0, 1, 4, 5])
    # PACK: 64 bits first b, then d; 128 bits first d, then b; right behind each other
    for t in range(40):
        b, d, eb, ed = r.sample(range(32), 2) + r.sample(range(8, 32), 2)
        an = r.randrange(6); at = CA + BUF + 64 + r.randrange(560); g.seta(an, at)
        pix = t & 1
        old = lambda: [0xFE18 | an | (eb >> 4) << 7 | (ed >> 4) << 6, (eb & 15) << 12 | (ed & 15) << 8 | (7 if pix else 6)]
        def o64():
            q = (pack64(g.D[eb], g.D[ed], pix)); g.dcw(old(), 'the 64-bit form'); g.wr(g.A[an], q, 8); g.A[an] += 8
        def n128():
            name = 'PACKPIX' if pix else 'PACKUSWB'; g.dcw(w12(name, 0x18 | an, 0, b, d), name); g.wr(g.A[an], F[name](0, g.V[b], g.V[d]), 16); g.A[an] += 16
        for f in ((o64, n128, o64), (n128, o64, n128))[t >> 1 & 1]: f()
        if t % 3 == 0: g.list('VLOADM', 'ind', r.randrange(28), 4)
        g.all()
    return g


def pack64(b, d, pix):
    """PACKUSWB, PACK3216 of the 64-bit form: b, then d"""
    if pix: return jo([(x >> 19 & 31) << 11 | (x >> 10 & 63) << 5 | x >> 3 & 31 for x in (b >> 32, b & M32, d >> 32, d & M32)], 16)
    return jo([max(0, min(255, s(x >> k & 0xFFFF, 16))) for x in (b, d) for k in (48, 32, 16, 0)], 8)


def trap(g, w, vec, note=''):
    """these words: a trap at their address, and nothing changes"""
    g.n += 1; n = g.n
    g.p('move.l\t#%d,(tvec).l' % vec); g.p('move.l\t#t%d,(tpc).l' % n); g.p('move.l\t#t%dn,(tnext).l' % n)
    g.o.append('t%d:' % n); g.dcw(w, note); g.o.append('t%dn:\ttst.l\t(tvec).l\n\tbne.l\tunexp' % n)


def t_trap():
    g = P('trap', 5); r = g.r; g.start()
    known = {}
    for name, c, fix, kind, op, n in V128:
        for x in ([c, c | 0x40] if kind == 'LIST_A' else [c]): known.setdefault(x, []).append((fix, kind, name))
    # codes that are not in the table, a register, (a0), (a0)+; not those of the 64-bit form
    for c in range(0x40, 0x100):
        if c not in known:
            e = [2, 0x10, 0x18][c % 3]
            trap(g, [0xFE00 | e | r.choice([0, 0x40, 0x80, 0xC0]), r.randrange(256) << 8 | c], 11, 'no such code')
    trap(g, [0xFE10, 0x0000], 11, 'code 00: stays line F')
    g.all()
    # a field that has one value
    for name, c, fix, kind, op, n in V128:
        if isinstance(fix, int):
            ok = [f for f, _, _ in known[c]]
            for b in range(32):
                if b not in ok and name not in ('SPLATW', 'SPLATL'): trap(g, [0xFE02 | (b >> 4) << 7, (b & 15) << 12 | 0x400 | c], 11, name + ' b = %d' % b)
    g.all()
    for name, c, fix, kind, op, n in V128:
        w = lambda e, a5=0, b=3, d=4: w12(name, e, a5, b, d)
        if kind == 'PAIR': trap(g, w(2, d=31), 11, name + ' d = 31'); trap(g, w(0x10, d=31), 11)
        if kind.startswith('LIST'):
            m = 15 if kind == 'LIST_A' else 31
            for first, last in ((m, 1), (1, m), (m // 2 + 1, m // 2 + 1)): trap(g, w(0x10, b=first, d=last), 11, name + ' beyond the last')
            for e in (0, 8, 0x3C) + (() if op == 'LD' else (0x3A, 0x3B)): trap(g, w(e, b=0, d=0) + [0] * 4 * (e >= 0x3A), 11, name + ' mode %02X' % e)
            for e in (0x3D, 0x3E, 0x3F): trap(g, w(e, b=0, d=0), 11, name + ' mode %02X' % e)
        if kind == 'SPLAT': trap(g, w(0x3C) + [0] * 4, 11, name + ' #imm')
        if kind == 'MASK':
            for e in (0, 8, 0x3A, 0x3B, 0x3C): trap(g, w(e), 11, name + ' mode %02X' % e)
        if kind == 'STORE':
            for e in (0x3A, 0x3B, 0x3C): trap(g, w(e), 11, name + ' mode %02X' % e)
        if kind == 'TEX':
            for m in (0, 1, 2, 3, 4): trap(g, w(m << 3 | 2) + [0xC00B], 11, name + ' mode %d' % m)
            for e in (0x38, 0x39, 0x3A, 0x3B, 0x3C): trap(g, w(e) + [0xC00B], 11, name + ' mode %02X' % e)
            for m in (0x28, 0x30): trap(g, w(m | 2, 1) + [0xC00B], 11, name + ' A = 1')
            for x in (0x400B, 0xC003, 0xC80B, 0xC10B, 0xC01B, 0xC04B): trap(g, w(0x2A) + [x], 11, name + ' third word %04X' % x)
        elif kind != 'LIST_A':
            for e in (0x10, 0x18, 0x20, 0x28, 0x30, 0x38, 0x39): trap(g, w(e | (0 if e >= 0x38 else 1), 1, b=0 if kind.startswith('LIST') else 3, d=0 if kind.startswith('LIST') else 4) + [0] * (2 * (e == 0x39) + (e in (0x28, 0x30, 0x38))), 11, name + ' A = 1, mode %02X' % e)
        g.all()
    g.all()
    return g


def t_cas():
    g = P('cas', 6); r = g.r; probe(g, [0x0ED0, 0x5410], 4); g.start()
    def ccr(v): g.p('move.w\t#%d,ccr' % v); return v
    def check(x, d, want_d, m):
        """CCR under mask m, a register"""
        g.p('move.w\tccr,d7'); g.p('and.w\t#%d,d7' % m); g.p('cmp.w\t#%d,d7' % (x & m)); g.p('beq.s\t*+10'); g.p('moveq\t#2,d7'); g.p('bra.l\tfail')
    for i in range(150):
        sz = i % 3; n = 1 << sz; top = (1 << 8 * n) - 1; sg = '.' + 'bwl'[sz]
        # the move with nearly the same words, then the instruction itself
        holes(g)
        k = i % 4
        if k == 0: g.move('VMOVE16', 'inc', 'inc')
        elif k == 1: g.move(['VMOVE16C.BM', 'VMOVE16C.WM', 'VMOVE16'][sz], 'ind', 'ind', cnt=None if sz == 2 else r.randrange(8))
        elif k == 2: g.move('VMOVE16C', 'ind', 'ind', cnt=r.randrange(8))
        else: g.move('VMOVE8', 'inc', 'dec')
        mode = ['(a%d)', '(a%d)+', '-(a%d)', '20(a%d)', '4(a%d,d7.l*2)', 'abs'][i % 6]
        an = r.randrange(6); at = CA + BUF + 64 + 4 * r.randrange(150)
        if i % 5 == 0: at += r.randrange(4)                                  # not aligned: as the 68020
        c0 = r.randrange(32)
        if i % 3 != 2 or i % 2:
            dc, du = r.sample(range(6), 2); eq = r.random() < .5
            old = g.rd(at, n); g.setd(dc, r.getrandbits(32) & ~top | old if eq else r.getrandbits(32)); g.setd(du, r.getrandbits(32))
            ins = 'cas%s\td%d,d%d,' % (sg, dc, du); rng = None
        else:
            rn = r.randrange(6); a, b = sorted(r.getrandbits(8 * n - 1) for _ in range(2)); x = r.choice([a, b, r.getrandbits(8 * n - 1), 0, top >> 1])
            at = at if at + 2 * n < CA + BUF + BUFN else at - 16
            for q, v in ((0, a), (n, b)):
                g.p('move%s\t#$%X,($%08X).l' % (sg, v, at + q)); g.wr(at + q, v, n)
            g.setd(rn, x if sz == 2 else s(x, 8 * n) & M32); ins = 'cmp2%s\t' % sg; rng = (x < a or x > b, x in (a, b))
        if mode == 'abs': ea = '($%08X).l' % at
        else:
            off = {'(a%d)': 0, '(a%d)+': 0, '-(a%d)': n, '20(a%d)': -20, '4(a%d,d7.l*2)': -4 - 12}[mode]
            if rng and mode in ('(a%d)+', '-(a%d)'): mode, off = '(a%d)', 0
            g.seta(an, at + off); ea = mode % an
            if 'd7' in mode: g.p('moveq\t#6,d7')
        ccr(c0)
        if rng is None:
            g.p(ins + ea)
            m = old; c = g.D[dc] & top; d = (m - c) & top; h = 1 << (8 * n - 1)
            f = c0 & 16 | (8 if d & h else 0) | (4 if d == 0 else 0) | (2 if (m ^ c) & (m ^ d) & h else 0) | (1 if c > m else 0)
            if d == 0: g.wr(at, g.D[du] & top, n)
            else: g.D[dc] = g.D[dc] & ~top | m
            check(f, 0, 0, 31)
            if mode == '(a%d)+': g.A[an] += n
            if mode == '-(a%d)': g.A[an] -= n
        else:
            g.p(ins + ea + ',d%d' % rn); check(c0 & 16 | (4 if rng[1] else 0) | (1 if rng[0] else 0), 0, 0, 21)
            if not rng[0]: g.p(ins.replace('cmp2', 'chk2') + ea + ',d%d' % rn)
        g.setd(7, 0x1000 + i); g.all()
    for i in range(20):                                                      # CAS2
        holes(g); g.move('VMOVE16', 'ind', 'inc')
        a, b = CA + BUF + 64 + 4 * r.randrange(100), CA + BUF + 500 + 4 * r.randrange(60)
        x, y = g.rd(a, 4), g.rd(b, 4); e = [(1, 1), (1, 0), (0, 1), (0, 0)][i % 4]
        g.seta(0, a); g.seta(1, b); g.setd(0, x if e[0] else x ^ 0x100); g.setd(1, y if e[1] else y ^ 1); g.setd(2, r.getrandbits(32)); g.setd(3, r.getrandbits(32))
        g.p('cas2.l\td0:d1,d2:d3,(a0):(a1)'); z = e == (1, 1); g.p('move.w\tccr,d7'); g.p('btst\t#2,d7'); g.p('b%s.s\t*+10' % ('ne' if z else 'eq')); g.p('moveq\t#2,d7'); g.p('bra.l\tfail')
        if z: g.wr(a, g.D[2] & M32, 4); g.wr(b, g.D[3] & M32, 4)
        else: g.setd(7, 0); [g.D.__setitem__(k, g.D[k] & ~M32 | v) for k, v in ((0, x), (1, y))]
        g.setd(7, i); g.all()
    return g


def probe(g, w, vec):
    """for a part that a core may leave out: if its first instruction traps, the program passes at once"""
    g.p('move.l\t#pass,($%X).w' % (4 * vec)); g.p('lea\t($%08X).l,a0' % (BUF | CA)); g.p('suba.l\ta1,a1'); g.p('suba.l\ta2,a2'); g.p('moveq\t#0,d1')
    g.dcw(w); g.p('move.l\t#%s,($%X).w' % ({4: 'h_ill', 11: 'h_lf'}[vec], 4 * vec))


def t_haz(part='haz'):
    """a result and its user 0 to 3 instructions apart: V registers, E registers of the same number beside them, D registers between integer code and AMMX"""
    g = P(part, 8); r = g.r
    if part == 'tex': probe(g, w12('TEX', 0x28, 0, 1, 2) + [0x8008 | 2 << 12 | 1], 11)
    if part == 'move': probe(g, [0x0ED0, 0x5410], 4)
    g.start()
    def seq(steps):
        """the steps right behind each other: what sets addresses and values goes in front"""
        o, pre, body = g.o, [], []
        for f in steps:
            g.o = []; f()
            for x in g.o: (pre if x.startswith(('\tlea\t(', '\tmove.l\t#')) else body).append(x)
        g.o = o + pre + g.warm() + body
    free = lambda *no: r.choice([x for x in range(30) if x not in no and x + 1 not in no and x - 1 not in no])
    def fill(k, no):
        """k instructions that have nothing to do with it"""
        def f(n=free(*no)):
            g.op('VEOR', 'reg', n, n, a=n) if k & 1 else iadd(6, 6)
        return [f] * k
    def iadd(x, y): g.p('add.l\td%d,d%d' % (x, y)); g.D[y] = g.D[y] & ~M32 | (g.D[x] + g.D[y]) & M32
    def old(op, a, b, d):
        g.dcw(AM.enc(op, AM.rea(a), b, d), op); g.D[d] = AM.alu(op, g.D[a], g.D[b], g.D[d])
    if part == 'tex':
        for i in range(64):
            an, ax, ay = r.sample(range(6), 3)
            if i % 8 == 7: ay = ax
            dm, dn = (i, r.randrange(32)) if i < 32 else (r.randrange(32), i - 32)
            g.tex(i & 1, an, ax, ay, dm, dn, i >> 1 & 1); g.all()
        for i in range(32):                                                      # a result, and what uses it
            an, ax, ay = r.sample(range(6), 3); dn = r.choice([2, 3, 12, 30]); m = i >> 2 & 1
            seq([lambda: g.tex(0, an, ax, ay, 4, dn, m), *fill(i & 3, ()), lambda: iadd(dn, 1) if dn < 8 else old('por', dn, 9, 13), lambda: g.splat('SPLATB', 'reg', 5, a=dn)])
            g.all()
        return g
    if part == 'move':
        for name in ('VMOVE8', 'VMOVE16', 'VMOVE16.BM', 'VMOVE16.WM'):
            for sm in ['reg', 'ind', 'inc', 'dec', 'dis', 'abs.l']:
                for dm in ['reg', 'ind', 'inc', 'dec']:
                    if name == 'VMOVE8' and 'reg' in (sm, dm): continue
                    holes(g)
                    g.move(name, sm, dm, r.randrange(32) if sm == 'reg' else 0, r.randrange(32) if dm == 'reg' else 0); g.all()
            for sm in ('ind', 'inc', 'dec', 'dis'):
                for dm in ('ind', 'inc', 'dec'):
                    for _ in range(2): holes(g); g.move(name, sm, dm, same=True); g.all()
        for name in ('VMOVE16C', 'VMOVE16C.BM', 'VMOVE16C.WM'):
            for c in range(32):
                holes(g)
                v = [0, 1, 2, 7, 8, 9, 15, 16, 17, 0x10003, 0xFFFFFFFF, 0x80000000][c % 12] if c < 24 else c - 8
                if c < 8: g.setd(c, v)
                else:
                    o = 64 + 4 * r.randrange(150); g.p('move.l\t#$%08X,($%08X).l' % (v, CA + BUF + o)); g.wr(CA + BUF + o, v, 4)
                    g.list('DATALDM', 'ind', c, 1, off=o)
                sm = ['reg', 'ind', 'dis', 'abs.l'][c % 4]
                g.move(name, sm, 'ind', r.randrange(32) if sm == 'reg' else 0, cnt=c); g.all()
        # the moves: what stays illegal
        V16 = 0x0EC0
        for e, x in ((0, 0x11), (0x10, 0), (0, 0)): trap(g, [V16 | e, 0x4400 | x], 4, 'move8 with a V register')
        for hi in (0x04C0, 0x0AC0, 0x0CC0): trap(g, [hi | 0x10, 0x0400], 4, 'a counted move to a V register'); trap(g, [hi | 0, 0x0400], 4)
        for e in (0x30, 0x38, 0x3A, 0x3B): trap(g, [V16 | e, 0x5411] + [0] * (e != 0x10), 4, 'move16, source mode %02X' % e)
        for x in (0x28, 0x30, 0x38, 0x39, 0x3A, 0x3C): trap(g, [V16 | 0x10, 0x5400 | x] + [0] * (1 + (x == 0x39)), 4, 'move16, destination mode %02X' % x)
        for w2 in (0x5511, 0x5451, 0x5591): trap(g, [V16 | 0x10, w2], 4, 'move16, AA or BB with an address mode')
        def count(c):                                                            # the count of a counted move
            seq([lambda: iadd(7, c) if c < 8 else old('pand', 9, 12, c), *fill(r.randrange(3), ()), lambda: g.move('VMOVE16C', 'ind', 'ind', cnt=c)])
        for i in range(24):
            g.setd(7, r.choice([1, 2, 3, 5])); c = [3, 12, 5, 21][i % 4]
            g.setd(c, r.randrange(8)) if c < 8 else None
            count(c); g.all()
        return g
    a, b = 3, 20
    PV = [('logic', lambda d: g.op('VEOR', 'reg', b, d, a=a)), ('mul', lambda d: g.op('VMULLW', 'reg', b, d, a=a)), ('mem', lambda d: g.op('VSUB.W', 'ind', b, d, an=0)),
          ('mulmem', lambda d: g.op('VMUL88', 'inc', b, d, an=0)), ('first', lambda d: g.op('MERGEW', 'reg', b, d, a=a)), ('second', lambda d: g.op('MERGEB', 'reg', b, d - 1, a=a)),
          ('secmem', lambda d: g.op('UNPACKBUSW', 'ind', 0, d - 1, an=0)), ('load', lambda d: g.list('VLOADM', 'ind', d, 1, an=0)), ('last', lambda d: g.list('VLOADM', 'inc', d - 3, 4, an=0)),
          ('start', lambda d: g.list('VLOADM', 'ind', d, 3, an=0)), ('splat', lambda d: g.splat('SPLATW', 'reg', d, a=2)), ('splatm', lambda d: g.splat('SPLATB', 'ind', d, an=0)),
          ('splate', lambda d: g.splat('SPLATL', 'reg', d, a=17)), ('move', lambda d: g.list('VLOADM', 'dis', d, 1, an=0)), ('packreg', lambda d: g.store('PACKUSWB', 'reg', a, b, a=d))]
    CV = [('a', lambda d, x: g.op('VADD.B', 'reg', b, x, a=d)), ('b', lambda d, x: g.op('VSUB.B', 'reg', d, x, a=b)), ('bmem', lambda d, x: g.op('VAND', 'ind', d, x, an=1)),
          ('mula', lambda d, x: g.op('VMULHW', 'reg', b, x, a=d)), ('mulb', lambda d, x: g.op('VMULA', 'reg', d, x, a=b)), ('bsel', lambda d, x: g.op('BSEL', 'reg', a, d, a=b)),
          ('pairb', lambda d, x: g.op('MERGEL', 'reg', d, x, a=b)), ('store', lambda d, x: g.list('VSTOREM', 'ind', d, 1, an=1)), ('storelist', lambda d, x: g.list('VSTOREM', 'inc', d - 2, 4, an=1)),
          ('packd', lambda d, x: g.store('PACKUSWB', 'ind', b, d, an=1)), ('packb', lambda d, x: g.store('PACKPIX', 'inc', d, b, an=1)), ('mask', lambda d, x: g.store('STOREMASK', 'ind', d, 4, an=1)),
          ('again', lambda d, x: g.op('VNOR', 'reg', a, d, a=b))]
    n = 0
    for pn, pf in PV:
        for cn, cf in CV:
            for gap in range(3 if n % 2 else 4):
                n += 1; d = 8 + r.randrange(10)                                # 8 to 17: an E register has the same number
                d = d if d != b else 9
                x = free(a, b, d, d - 1, d + 1, d - 2, d - 3, d + 2)
                g.list('VLOADM', 'ind', r.choice([a, b]), 1, an=2)
                seq([lambda: pf(d)] + fill(gap, (a, b, d, d - 1, d + 1, d - 2, d - 3, d + 2, x)) + [lambda: cf(d, x)])
                if n % 3 == 0: g.all()
        g.list('VLOADM', 'ind', 8, 12); g.all()
    # E and V of one number: one written, the other used right behind it
    for i in range(96):
        d = 8 + r.randrange(24); gap = i % 4
        if i & 4: st = [lambda: old('paddw', 30, 29, d), *fill(gap, (d, 9, 10)), lambda: g.op('VADD.W', 'reg', d, 9 if d != 9 else 11, a=d)]
        else: st = [lambda: g.op('VMULLW', 'reg', 30 if d != 30 else 28, d, a=29), *fill(gap, (d, 30, 29, 28)), lambda: old('paddb', d, d, 8 + (d + 5) % 24)]
        if i & 8: st = st[::-1] + st
        seq(st)
        if i % 3 == 2: g.list('VLOADM', 'ind', r.randrange(28), 4); g.list('DATALDM', 'ind', 8 + r.randrange(20), 4); g.all()
    # the same with stores: one written, the other stored
    def olds(op, d, an):
        x, _, at, _ = g.ea('ind', 8, an=an); g.dcw(AM.enc(op, (x >> 3, x & 7, 0), *((d, 0) if op == 'store' else (0, d))), '%s %d' % (op, d))
        if op == 'store': g.wr(at, g.D[d], 8)
        else: g.D[d] = g.rd(at, 8)
    VST = [lambda d: g.list('VSTOREM', 'ind', d, 1, an=1), lambda d: g.list('VSTOREM', 'inc', d - 1, 3, an=1), lambda d: g.store('STOREMASK', 'ind', d, 4, an=1), lambda d: g.store('PACKUSWB', 'ind', d, 31, an=1)]
    EW = [lambda d: old('paddw', 30, 29, d), lambda d: old('pmull', 30, 29, d), lambda d: olds('load', d, 0)]
    VW = [lambda d: g.op('VSUB.W', 'reg', 30, d, a=29), lambda d: g.op('VMULLW', 'reg', 30, d, a=29), lambda d: g.list('VLOADM', 'ind', d, 1, an=0)]
    for i in range(120):
        d = 9 + r.randrange(18); gap = i % 5; w = i // 5 % 3
        if i % 5 == 0: g.list('VLOADM', 'ind', r.randrange(28), 4); g.list('DATALDM', 'ind', 8 + r.randrange(20), 4)
        seq([lambda: EW[w](d), *fill(gap, (d, 30, 29)), lambda: VST[i // 15 % 4](d)] if i < 60 else [lambda: VW[w](d), *fill(gap, (d, 30, 29)), lambda: olds('store', d, 1)])
        if i % 5 == 4: g.all()
    # a mask that has just been loaded
    for i in range(24):
        d, gap = [3, 12, 6, 27][i % 4], i // 8; f = i // 4 % 2
        seq([lambda: g.list('DATALDM', 'ind', d - f, 1 + f, an=0) if d < 8 or i // 8 else olds('load', d, 0), *fill(gap, (a,)), lambda: g.store('STOREMASK', 'ind', a, d, an=1)])
        if i % 4 == 3: g.all()
    # D0-D7 between integer code and AMMX, E registers between AMMX and what reads them as data registers
    use = [lambda d: g.store('STOREMASK', 'ind', a, d, an=1), lambda d: g.splat('SPLATB', 'reg', 24, a=d), lambda d: g.splat('SPLATL', 'reg', 25, a=d),
           lambda d: g.list('DATASTM', 'ind', d, 2, an=1), lambda d: old('por', d, 9, 22), lambda d: old('peor', 9, d, 23), lambda d: g.list('DATASTM', 'inc', d - 1, 3, an=1)]
    for i in range(8 * len(use)):
        d, u, gap = 1 + i % 5, use[i % len(use)], i // len(use) % 4
        seq([lambda: iadd(7, d), *fill(gap * (i // (4 * len(use)) == 0), (a, 24, 25)), lambda: u(d), lambda: iadd(7, d)])              # written before, and right behind
        e = 10 + i % 18
        seq([lambda: old('psubw' if i // (4 * len(use)) else 'pmull', 9, 8, e), *fill(gap, (a, 24, 25)), lambda: u(e), lambda: old('peor', 9, 8, e)])
        if i % 2: g.all()
    load = [lambda d: g.list('DATALDM', 'ind', d, 2, an=0), lambda d: old('paddw', 9, 10, d), lambda d: old('pmul88', 9, 10, d), lambda d: g.list('DATALDM', 'inc', d - 1, 2, an=0)]
    for i in range(48):
        d, l, gap = 1 + i % 5, load[i % 4], i // 4 % 4
        seq([lambda: l(d), *fill(gap, ()), lambda: iadd(d, 0), lambda: iadd(0, 7)])
        if i % 4 == 3: g.all()
    return g


def t_tex(): return t_haz('tex')


def t_move(): return t_haz('move')


def t_rand(seed, blocks=90):
    g = P('rand %d' % seed, 1000 + seed, dtt0=[0x0200C020, 0x0200C000, 0x0200C020, 0x0200C040][seed % 4]); r = g.r
    g.start(); last = [0, 1]; lastd = [0]
    for n in range(8): g.fint(n, r.randrange(-1000, 1000))
    def reg(top=32):                                                         # often one that has just been written
        return min(r.choice(last), top - 1) if r.random() < .45 else r.randrange(top)
    def dreg(top=32):                                                        # a mask, a count, a source of SPLAT: the same for D and E registers
        x = r.choice(lastd); return x if r.random() < .5 and x < top else r.randrange(top)
    for blk in range(blocks):
        g.list('VLOADM', 'ind', r.randrange(28), 4)
        if r.random() < .6: g.p('move.w\t#$2000,sr'); g.p('move.w\t#%d,(IRQIN).l' % r.randrange(1, 120))
        for i in range(r.randrange(8, 26)):
            if i % 9 == 0: g.o += g.warm()
            if r.random() < .12: g.fp(P.MEM); continue
            k = r.random(); w = []; D0 = list(g.D)
            if k < .46:
                n = r.choice(LANEOPS); m = r.choice(['reg'] * 3 + [r.choice(P.RDM + ['imm'])])
                w = g.op(n, m, reg(), reg(31 if ROW[n][3] == 'PAIR' else 32), a=reg())
            elif k < .54: w = g.store(r.choice(['PACKUSWB', 'PACKPIX']), r.choice(P.MEM + ['reg']), reg(), reg(), a=reg())
            elif k < .59: w = g.store('STOREMASK', r.choice(P.MEM), reg(), dreg())
            elif k < .65: w = g.splat(r.choice(['SPLATB', 'SPLATW', 'SPLATL']), *((lambda m: (m, r.randrange(32), dreg()))(r.choice(['reg', 'reg'] + P.RDM))))
            elif k < .78: w = g.list(r.choice(['VLOADM', 'VSTOREM']), r.choice(P.MEM), *(lambda c: (r.randrange(33 - c), c))(r.choice([1, 1, 1, 2, 3, 6])))
            elif k < .81: g.list(r.choice(['DATALDM', 'DATASTM']), r.choice(P.MEM), *(lambda c: (r.randrange(33 - c), c))(r.choice([1, 2, 5])))
            elif k < .83: g.list(r.choice(['ADDRLDM', 'ADDRSTM']), r.choice(P.MEM), *r.choice([(0, 3), (8, 8), (11, 2), (4, 2)]))
            elif k < .90:
                n = r.choice(['VMOVE8', 'VMOVE16', 'VMOVE16.BM', 'VMOVE16.WM', 'VMOVE16C', 'VMOVE16C.BM', 'VMOVE16C.WM'])
                c = n.startswith('VMOVE16C')
                if not c and r.random() < .2: g.move(n, r.choice(['ind', 'inc', 'dec', 'dis']), r.choice(['ind', 'inc', 'dec']), same=True)
                else: g.move(n, r.choice(['ind', 'dis', 'abs.l'] + [] if c or n == 'VMOVE8' else ['ind', 'inc', 'dec', 'reg']), 'ind' if c else r.choice(['ind', 'inc', 'dec']), r.randrange(8), cnt=dreg() if c else None)
            elif k < .96: g.old()
            else:
                x, y = dreg(8), r.randrange(8); g.p('add.l\td%d,d%d' % (x, y)); g.D[y] = g.D[y] & ~M32 | (g.D[x] + g.D[y]) & M32
            if w: last = w
            lastd = [n for n in range(32) if g.D[n] != D0[n]] or lastd
            if r.random() < .06:                                             # a path that is not taken, in front of it a wrong guess
                g.labels += 1; l = 'w%d' % g.labels; g.p('cmp.l\td0,d0'); g.p('beq.s\t' + l)
                x = g.r.randrange(32); g.dcw(w12('VADD.B', x & 15, x >> 4, x, r.randrange(32))); g.dcw(w12('PACKUSWB', 0x10 | r.randrange(6), 0, x, x)); g.o.append(l + ':')
        for n in range(8): g.fst('abs.l', n)
        g.p('move.w\t#$2700,sr'); g.all()
    return g


def t_mix(seed, rounds=120):
    """two programs, one in the 64-bit and one in the 128-bit form, and an interrupt that goes from one to the other.  The switch saves the integer registers and the FPU (FSAVE, FMOVEM) only:
    what circuits both forms share must keep the E registers and the V registers apart.  Expected is what each one gives alone."""
    g = P('mix %d' % seed, 5000 + seed, dtt0=[0x0200C020, 0x0200C000, 0x0200C020, 0x0200C040][seed % 4]); r = g.r
    g.start()
    h = P('', 0); h.r, h.V, h.D, h.mem = r, g.V, [0] * 32, g.mem             # the 128-bit one: V and B registers, D0-D7 and A0-A6 of its own; no E register
    g.hi, h.lo, h.px = 320, 384, 'q'
    h.A = [BUF | CA] * 8 + g.A[8:]; MEM = [m for m in P.MEM if m not in ('abs.w', 'mi')]
    g.p('movem.l\td0-d7/a0-a6,(AREA).l')
    for i, x in enumerate(h.D[:8] + h.A[:7]): g.p('move.l\t#$%08X,(AREA+%d).l' % (x, 64 + 4 * i))
    for rnd in range(rounds):
        g.p('jsr\t(go).l'); g.p('dc.l\tra%d,rb%d' % (rnd, rnd)); mark = len(g.o)
        g.o.append('ra%d:' % rnd)
        for n in range(8): g.fint(n, r.randrange(-1000, 1000))                # (FP0-FP7 do not outlast a round)
        for i in range(r.randrange(25, 70)):
            if i % 11 == 0: g.o += g.warm()
            if r.random() < .15: g.fp([m for m in P.M64])
            elif r.random() < .85: g.old()
            else: x, y = r.randrange(8), r.randrange(8); g.p('add.l\td%d,d%d' % (x, y)); g.D[y] = g.D[y] & ~M32 | (g.D[x] + g.D[y]) & M32
        for n in range(8): g.fst('abs.l', n)
        g.p('jmp\t(tend).l')
        h.o.append('rb%d:' % rnd); last = [0, 1]
        for n in range(8): h.fint(n, r.randrange(-1000, 1000))
        reg = lambda top=32: min(r.choice(last), top - 1) if r.random() < .4 else r.randrange(top)
        h.list('VLOADM', 'ind', r.randrange(28), 4)
        for i in range(r.randrange(20, 50)):
            if i % 11 == 0: h.o += h.warm()
            if r.random() < .12: h.fp(MEM); continue
            k, w = r.random(), []
            if k < .7: n = r.choice(LANEOPS); w = h.op(n, r.choice(['reg', 'reg', r.choice(MEM + ['pc', 'imm'])]), reg(), reg(31 if ROW[n][3] == 'PAIR' else 32), a=reg())
            elif k < .8: w = h.store(r.choice(['PACKUSWB', 'PACKPIX']), r.choice(MEM + ['reg']), reg(), reg(), a=reg())
            elif k < .84: h.store('STOREMASK', r.choice(MEM), reg(), r.randrange(8))
            elif k < .88: w = h.splat('SPLAT' + r.choice('BWL'), 'reg', r.randrange(32), a=r.randrange(8))
            elif k < .93:
                n = r.choice(['VMOVE8', 'VMOVE16', 'VMOVE16.BM', 'VMOVE16.WM', 'VMOVE16C', 'VMOVE16C.BM', 'VMOVE16C.WM'])
                c = n.startswith('VMOVE16C')
                if not c and r.random() < .2: h.move(n, r.choice(['ind', 'inc', 'dec', 'dis']), r.choice(['ind', 'inc', 'dec']), same=True)
                else: h.move(n, r.choice(['ind', 'dis', 'abs.l'] + [] if c or n == 'VMOVE8' else ['ind', 'inc', 'dec', 'reg']), 'ind' if c else r.choice(['ind', 'inc', 'dec']), r.randrange(8), cnt=r.randrange(8) if c else None)
            elif k < .97: w = h.list(r.choice(['VLOADM', 'VSTOREM']), r.choice(MEM), *(lambda c: (r.randrange(33 - c), c))(r.choice([1, 1, 2, 4])))
            else: h.list('ADDRLDM', r.choice(MEM), 8, 8)
            if w: last = w
        for n in range(8): h.fst('abs.l', n)
        h.p('jmp\t(tend).l'); h.pools()
        g.o += h.o; h.o = []; g.pools(); g.o.append('\tcnop\t0,2')
        g.A[8:] = h.A[8:]
        g.o.insert(mark, 'rc%d:' % rnd); body, g.o = g.o[mark:], g.o[:mark]
        g.all()                                                              # (the call and the digests; A: those of the 64-bit program)
        q = [x & M32 for x in h.D[:8]] + h.A[:7]
        g.p('jsr\t(all2).l'); g.p('dc.l\t$%08X' % digest(q)); g.p('bra.w\trd%d' % rnd)
        g.o += body + ['rd%d:' % rnd]
    return g


MIXSUB = """; both programs of a round: their addresses follow the call
AREA	equ	$010D1000		; D0-D7, A0-A6 of the 64-bit program, + 64 of the other one
STK2	equ	$01006000
go:	movem.l	(sp)+,a0
	movem.l	(a0)+,a1/a2
	move.l	a0,(ret).l
	move.l	sp,(msp).l
	clr.l	(cur).l			; cur, done
	lea	(STK2).l,sp		; the other one: as if it had been interrupted in front of its first instruction
	clr.w	-(sp)
	move.l	a2,-(sp)
	move.w	#$2000,-(sp)
	lea	(AREA+124).l,a0
	moveq	#14,d0
.c:	move.l	-(a0),-(sp)
	dbra	d0,.c
	clr.l	-(sp)			; the FPU as after a reset
	moveq	#26,d0
.f:	clr.l	-(sp)
	dbra	d0,.f
	move.l	sp,(tcb).l
	lea	(STK-256).l,sp
	move.l	a1,-(sp)
	bsr.s	timer
	movem.l	(AREA).l,d0-d7/a0-a6
	move.w	#$2000,sr
	rts
timer:	move.l	(rs).l,d0		; 30 to 93 clocks from here
	mulu.l	#$2C9277B5,d0
	add.l	#$AC564B05,d0
	move.l	d0,(rs).l
	swap	d0
	and.w	#63,d0
	add.w	#30,d0
	move.w	d0,(IRQIN).l
	rts
h_irq:	move.w	#0,(IPLREG).l
	movem.l	d0-d7/a0-a6,-(sp)
	tst.w	(done).l
	bne.s	.back
	addq.l	#1,(nsw).l
	fsave	-(sp)
	fmovem.x fp0-fp7,-(sp)
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	move.l	(tcb).l,d0		; the other one's stack
	move.l	sp,(tcb).l
	move.l	d0,sp
	eor.w	#1,(cur).l
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
	frestore (sp)+
	bsr.s	timer
.back:	movem.l	(sp)+,d0-d7/a0-a6
	rte
; a program has ended
tend:	move.w	#$2700,sr
	tst.w	(cur).l
	bne.s	.b
	movem.l	d0-d7/a0-a6,(AREA).l
	bra.s	.e
.b:	movem.l	d0-d7/a0-a6,(AREA+64).l
.e:	tst.w	(done).l
	bne.s	.both
	move.w	#1,(done).l
	eor.w	#1,(cur).l
	move.l	(tcb).l,sp
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
	frestore (sp)+
	movem.l	(sp)+,d0-d7/a0-a6
	rte
.both:	move.w	#0,(IPLREG).l
	move.l	(msp).l,sp
	move.l	(ret).l,-(sp)
	movem.l	(AREA).l,d0-d7/a0-a6
	rts
all2:	movem.l	d0/d1/a0/a1,-(sp)
	move.l	16(sp),a1
	move.w	#10,(tno).l
	lea	(AREA+64).l,a0
	moveq	#15,d1
	bsr	dig
	move.l	a1,16(sp)
	movem.l	(sp)+,d0/d1/a0/a1
	rts
	cnop	0,4
cur:	dc.w	0
done:	dc.w	0
tcb:	dc.l	0
msp:	dc.l	0
ret:	dc.l	0
nsw:	dc.l	0
rs:	dc.l	$1234567
"""


if __name__ == '__main__':
    a = sys.argv[1:]
    g = {'rand': t_rand, 'mix': t_mix}[a[0]](int(a[1])) if a[1:] else {'ops': t_ops, 'ea': t_ea, 'lists': t_lists, 'regs': t_regs, 'trap': t_trap, 'cas': t_cas, 'haz': t_haz, 'tex': t_tex, 'move': t_move, 'add32': t_add32}[a[0]]()
    if a[0] == 'mix':
        i, j = SUBS.index('; an interrupt: it uses'), SUBS.index('; line F (11)')
        SUBS = SUBS[:i] + MIXSUB + SUBS[j:]
        g.p('move.l\t(nsw).l,(LOGREG).l')
    g.write()

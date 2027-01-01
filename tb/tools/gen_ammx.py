#!/usr/bin/env python3
"""AMMX test programs for tb_ap68040 (doc/AMMX.md).

  gen_ammx.py dir            > asm/t_ammx.s     directed: the PRM's examples,
                                                every EA mode, the forms that
                                                trap, faults and restarts
  gen_ammx.py two            > asm/t_ammx2.s    directed: TRANSHI/LO, BFLYW, UNPACK1632 (two
                                                results), PACKUSWB, PACK3216
  gen_ammx.py ops            > asm/t_ammx_ops.s 1,000 random operands for each instruction:
                                                a check sum over the results
  gen_ammx.py rand SEED [cb] > build/x.s        random: AMMX among integer
                                                code, wrong paths, interrupts
                                                (cb: copyback, no interrupts);
                                                SEED 1: asm/t_ammx_rand.s

The random programs' expected values come from the model below, written from
the Apollo 68080 PRM's text, not from the RTL.  Every AMMX instruction is
emitted as dc.w from enc(); check_enc() (gen_ammx.py enc) compares enc()
with vasm's encodings.
"""
import random
import sys

M64 = (1 << 64) - 1
OPS = dict(load=0x01, store=0x04, storem=0x05, pand=0x08, por=0x09, peor=0x0A, pandn=0x0B, pavgb=0x0C,
           paddb=0x10, paddw=0x11, psubb=0x12, psubw=0x13, paddusb=0x14, paddusw=0x15, psubusb=0x16, psubusw=0x17,
           pcmpeqb=0x20, pcmpeqw=0x21, pcmphib=0x22, pcmphiw=0x23, storec=0x24, storeilm=0x25, storem3=0x26,
           c2p=0x28, bsel=0x29, pcmpgeb=0x2C, pcmpgew=0x2D, pcmpgtb=0x2E, pcmpgtw=0x2F,
           pminsb=0x30, pminsw=0x31, pminub=0x32, pminuw=0x33, pmaxsb=0x34, pmaxsw=0x35, pmaxub=0x36, pmaxuw=0x37,
           pmul88=0x18, pmulh=0x1A, pmull=0x1B,
           transhi=0x02, translo=0x03, packuswb=0x06, pack3216=0x07, bflyw=0x1D, unpack1632=0x1E,
           loadi=0x01, storei=0x04, pmula=0x19, bflyb=0x1C, minterm=0x2A, lslq=0x38, lsrq=0x39)
STORES = ('store', 'storem', 'storec', 'storeilm', 'storem3')
PACKS = ('packuswb', 'pack3216')                     # b and d, both sources, to <vea>
TRANS = ('transhi', 'translo')                       # four registers to a pair
PAIRS = ('bflyw', 'unpack1632', 'bflyb')             # <vea> (and b) to a pair
INDEX = ('loadi', 'storei')                          # the number of the other register is in register d, b: enc(.., 1, d), enc(.., b, 1)
REGN = ['d%d' % i for i in range(8)] + ['e%d' % i for i in range(24)]


def enc(op, ea, b=0, d=0):
    """ea: (mode, reg, A bit); b, d: 0-31.  The two words."""
    m, r, a = ea
    return (0xFE00 | a << 8 | (b >> 4) << 7 | (d >> 4) << 6 | m << 3 | r,
            (b & 15) << 12 | (d & 15) << 8 | OPS[op])


def vperm(n, a, b, d):
    """VPERM #n,a,b,d: its four words"""
    return (0xFE3F | (a >> 4) << 8 | (b >> 4) << 7 | (d >> 4) << 6, (b & 15) << 12 | (d & 15) << 8 | a & 15, n >> 16, n & 0xFFFF)


def mac(t, ea, dn, A, B, sc=0):
    """MACL <ea>,Dn: t 0 add, 1 add to A and subtract from B, 3 subtract"""
    return (0x4C00 | ea[0] << 3 | ea[1], dn << 12 | t << 10 | 0x20 | B << 4 | sc << 2 | A)


def macm(acc, t, x, y, A, B, sc=0):
    """the model: 48-bit accumulators, the product's bits 71-24"""
    v = sx(x, 32) * sx(y, 32)
    v = (v * 2 if sc == 1 else v >> 1 if sc == 3 else v) >> 24
    for n in {A, B}:
        acc[n] = (acc[n] + (-v if (t == 3 or (t == 1 and n != A)) else v)) & (1 << 48) - 1


def rea(n):
    return ((n >> 3) & 1, n & 7, n >> 4)


# ------------------------------------------------------------------- model
def lanes(v, w):
    return [(v >> (64 - w * (i + 1))) & ((1 << w) - 1) for i in range(64 // w)]


def join(l, w):
    v = 0
    for x in l:
        v = v << w | (x & ((1 << w) - 1))
    return v


def sx(x, w):
    return x - (1 << w) if x >> (w - 1) else x


def perm(n, a, b):
    return join([(lanes(a, 8) + lanes(b, 8))[(n >> (28 - 4 * i)) & 15] for i in range(8)], 8)


def alu(op, a, b, d):
    """d = op(<vea>, b)  (d: its old value, BSEL)"""
    w = 16 if op.endswith('w') else 8
    if op == 'load':  return a
    if op == 'pand':  return a & b
    if op == 'por':   return a | b
    if op == 'peor':  return a ^ b
    if op == 'pandn': return ~a & b & M64
    if op == 'bsel':  return (a & b) | (d & ~b & M64)
    if op == 'c2p':
        return join([sum(((x >> (7 - k)) & 1) << (7 - i) for i, x in enumerate(lanes(a, 8))) for k in range(8)], 8)
    if op == 'lslq':  return b << (a & 63) & M64
    if op == 'lsrq':  return b >> (a & 63)
    if op == 'pmula':
        o = []
        for x, y in zip(lanes(a, 32), lanes(b, 32)):
            al = x >> 24
            o += [y & 0xFFFFFF if al == 255 else join([0] + [min(255, (x >> k & 255) + (al * (y >> k & 255) >> 8)) for k in (16, 8, 0)], 8)]
        return join(o, 32)
    if op[:4] == 'pmul':
        return join([sx(x, 16) * sx(y, 16) >> {'h': 16, 'l': 0, '8': 8}[op[-1]] for x, y in zip(lanes(a, 16), lanes(b, 16))], 16)
    if op == 'pavgb': return join([(x + y + 1) >> 1 for x, y in zip(lanes(a, 8), lanes(b, 8))], 8)
    top = (1 << w) - 1
    f = {'paddus': lambda x, y: min(x + y, top), 'psubus': lambda x, y: max(y - x, 0),
         'padd': lambda x, y: x + y, 'psub': lambda x, y: y - x,
         'pcmpeq': lambda x, y: top * (x == y), 'pcmphi': lambda x, y: top * (y > x),
         'pcmpge': lambda x, y: top * (sx(y, w) >= sx(x, w)), 'pcmpgt': lambda x, y: top * (sx(y, w) > sx(x, w)),
         'pminu': min, 'pmaxu': max,
         'pmins': lambda x, y: min(sx(x, w), sx(y, w)), 'pmaxs': lambda x, y: max(sx(x, w), sx(y, w))}[op[:-1]]
    return join([f(x, y) for x, y in zip(lanes(a, w), lanes(b, w))], w)


def minterm(a):
    """a: the four registers; the last one is the truth table"""
    return sum((a[3] >> ((a[0] >> i & 1) * 4 + (a[1] >> i & 1) * 2 + (a[2] >> i & 1)) & 1) << i for i in range(64))


def pack(op, b, d):
    l = lanes(b, 16) + lanes(d, 16)
    if op == 'packuswb': return join([max(0, min(255, sx(x, 16))) for x in l], 8)
    l = lanes(b, 32) + lanes(d, 32)
    return join([(x >> 19 & 31) << 11 | (x >> 10 & 63) << 5 | x >> 3 & 31 for x in l], 16)


def two(op, a, b=0):
    """the pair's two values; TRANS: a = the four registers"""
    if op in TRANS:
        m = [lanes(x, 16)[2 * (op == 'translo'):][:2] for x in a]
        return [join([x[i] for x in m], 16) for i in (0, 1)]
    if op in ('bflyw', 'bflyb'): return alu('padd' + op[-1], a, b, 0), alu('psub' + op[-1], a, b, 0)
    # the lower bits: the upper ones again (the PRM shows only 0 and all ones)
    f = lambda c, n: c << 8 - n | c >> 2 * n - 8
    l = [f(x >> 11, 5) << 16 | f(x >> 5 & 63, 6) << 8 | f(x & 31, 5) for x in lanes(a, 16)]
    return join(l[:2], 32), join(l[2:], 32)


def mask(op, b, d, dn):
    """which of the 8 bytes a store writes (d: register, dn: its number)"""
    if op == 'store':    return [1] * 8
    if op == 'storem':   return [(d >> (7 - i)) & 1 for i in range(8)]
    if op == 'storeilm': return [1 - (x & 1) for x in lanes(d, 8)]
    if op == 'storec':
        n = sx(d & 0xFFFFFFFF, 32)
        return [int(i < n) for i in range(8)]
    m = dn & 3
    if m == 0: return [x >> 31 for x in lanes(b, 32) for _ in range(4)]
    if m == 1: return [int(x != 0) for x in lanes(b, 8)]
    if m == 2: return [int(x != 0xF81F) for x in lanes(b, 16) for _ in range(2)]
    return [1 - (x >> 15) for x in lanes(b, 16) for _ in range(2)]


# ----------------------------------------------------------------- output
HEAD = """; generated by tb/tools/gen_ammx.py (%s) - do not edit
FAILREG	equ	$F100
DONEREG	equ	$F102
BUF	equ	$C000
RES	equ	$C400
STK	equ	$B800

	org	0
	dc.l	STK
	dc.l	start
	dc.l	berr
	rept	8
	dc.l	unexp
	endr
	dc.l	linef
	rept	14
	dc.l	unexp
	endr
	dc.l	irq2
	rept	229
	dc.l	unexp
	endr

	org	$400
"""
TAIL = """
pass:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#999,d7
; the failure's number in d7
fail:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
"""


def dcw(words, note=''):
    return '\tdc.w\t' + ','.join(w if isinstance(w, str) else '$%04X' % w for w in words) + ('\t; ' + note if note else '')


def qw(v):
    return [(v >> s) & 0xFFFF for s in (48, 32, 16, 0)]


def dcq(v):
    return '\tdc.l\t$%08X,$%08X' % (v >> 32, v & 0xFFFFFFFF)


def d_int(p, num):
    """the 68080's integer instructions"""
    # MACL: the PRM's example (acc1 starts with $123456789A: loaded by products)
    acc = [0, 0]
    def m(t, x, y, A, B, sc=0, e=None):
        if e is None:
            p('\tmove.l\t#$%08X,d1\n\tmove.l\t#$%08X,d2' % (x, y)); p(dcw(mac(t, (0, 1), 2, A, B, sc), 'mac'))
        else:
            p('\tmove.l\t#$%08X,(BUF+60).l\n\tmove.l\t#$%08X,d2' % (x, y)); p(dcw(mac(t, e[0], 2, A, B, sc) + e[1], 'mac mem'))
        macm(acc, t, x, y, A, B, sc)
    def ma(n, d=0):
        v = acc[n] >> 8 & 0xFFFFFFFF; acc[n] = 0
        p('\tmoveq\t#-1,d%d' % d); p(dcw((0x4E7A, d << 12 | 0x81C + n), 'movec acc%d,d%d' % (n, d)))
        p('\tmove.w\t#%d,d7\n\tcmp.l\t#$%08X,d%d\n\tbne\tfail' % (num(), v, d))
    ma(0); ma(1)                                    # (0 after reset)
    m(0, 0x12345678, 0x7FFFFFFF, 1, 1); m(1, 0x01020304, 0x00200030, 0, 1); ma(0); ma(1, 3); ma(0); ma(1)
    C = [0, 1, 0xFFFFFFFF, 0x80000000, 0x7FFFFFFF, 0x5A82799A, 0xC0000001, 0x00FF00FF]
    for i, x in enumerate(C):
        for j, y in enumerate(C):
            t = [0, 1, 3][(i + j) % 3]
            if t == 1 and i & 1 == j >> 1 & 1: t = 0      # (MASAC with one accumulator: doc/ISA.md 8.2)
            m(t, x, y, i & 1, j >> 1 & 1, [0, 1, 3][(i + 2 * j) % 3 if i != 3 else 0])
        ma(0); ma(1)
    for k in range(5): m(0, 0x80000000, 0x80000000, 0, 0)     # into the upper 8 bits and back
    for k in range(4): m(3, 0x80000000, 0x80000000, 0, 0)
    ma(0)
    for k in range(9): m(0, 0x00FFFFFF, 3, 1, 1)              # the lower 8 bits add up
    ma(1)
    # memory: (a0)+, -(a0), d16(a0), 0(a0,d3.l*4), abs.l; #imm; and the flags
    p('\tmoveq\t#4,d3')
    for pre, e, post in [('BUF+60', ((3, 0), ()), 'BUF+64'), ('BUF+64', ((4, 0), ()), 'BUF+60'), ('BUF+20', ((5, 0), (40,)), 'BUF+20'),
                         ('BUF+44', ((6, 0), (0x3C00,)), 'BUF+44'), ('BUF', ((7, 1), (0, 'BUF+60')), 'BUF')]:
        p('\tlea\t(%s).l,a0' % pre); m(0, 0x40000000, 0x20000004, 0, 1, 1, e); ma(0); ma(1)
        p('\tmove.w\t#%d,d7\n\tcmp.l\t#%s,a0\n\tbne\tfail' % (num(), post))
    p('\tmove.l\t#$40000000,d2'); p(dcw(mac(3, (7, 4), 2, 1, 1) + (0x1234, 0x5678))); macm(acc, 3, 0x12345678, 0x40000000, 1, 1)
    p('\tmove\t#$1B,ccr'); p(dcw(mac(0, (0, 2), 2, 0, 0))); macm(acc, 0, 0x40000000, 0x40000000, 0, 0)
    p('\tmove\tccr,d4\n\tmove.w\t#%d,d7\n\tcmp.w\t#$1B,d4\n\tbne\tfail' % num()); ma(0); ma(1)
    # MULS.L (bit 5 clear) is what it was
    p('\tmove.l\t#-3,d1\n\tmoveq\t#7,d2\n\tmuls.l\td1,d2\n\tmove.w\t#%d,d7\n\tcmp.l\t#-21,d2\n\tbne\tfail' % num()); ma(0)
    # user mode: MOVEC from ACC0 is allowed, to VBR it is not
    p('\tmove.l\t#privv,($20).w\n\tmove.l\t#ill,($10).w\n\tlea\t(STK-512).l,a0\n\tmove.l\ta0,usp\n\tcpusha\tdc')
    p('\tmove.w\t#%d,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#privi,(lfpc).l\n\tmove.l\t#privn,(lfnx).l\n\tandi.w\t#$DFFF,sr' % num())
    m(0, 0x7FFFFFFF, 0x7FFFFFFF, 0, 0); ma(0)
    p('privi:\tmovec\td0,vbr\nprivn:\tcmp.l\t#1,(lfn).l\n\tbne\tfail')      # (the handler goes on in supervisor mode)
    # user mode: SR can be read, ORI #$800 and ANDI #$F7FF write its bit 11 (the Apollo bit) and nothing else; any other is a violation
    for i, (w, on, v) in enumerate([('ori.w\t#$0801,sr', 1, 0x0800), ('eori.w\t#$0800,sr', 1, 0x0800), ('andi.w\t#$F7FE,sr', 0, 0), ('ori.w\t#$2800,sr', 0, 0)]):
        p('\tclr.l\t(lfn).l\n\tmove.l\t#sv%d,(lfpc).l\n\tmove.l\t#sv%dn,(lfnx).l\n\tandi.w\t#$DFFF,sr\n\tmove\t#$15,ccr' % (i, i))
        p('\tori.w\t#$0800,sr\n\tmove.w\tsr,d4\n\tandi.w\t#$F7FF,sr\n\tmove.w\tsr,d5' + ('\n\tori.w\t#$0800,sr' if on else ''))
        p('sv%d:\t%s\nsv%dn:\tmove.w\tsr,d6\n\tandi.w\t#$F7FF,sr' % (i, w, i))
        p('\tmove.w\t#%d,d7\n\tand.w\t#$F81F,d4\n\tcmp.w\t#$0815,d4\n\tbne\tfail\n\tand.w\t#$F81F,d5\n\tcmp.w\t#$0015,d5\n\tbne\tfail' % num())
        p('\tand.w\t#$F81F,d6\n\tcmp.w\t#$%04X,d6\n\tbne\tfail\n\tcmp.l\t#1,(lfn).l\n\tbne\tfail' % (0x2015 | v))
    # what is no MACL: illegal, at its address, nothing changed
    m(0, 0x7FFFFFFF, 0x7FFFFFFF, 0, 0)
    for i, w in enumerate([0x2820, 0x2420, 0x2431, 0x2028, 0x2022, 0xA020]):
        p('\tmove.w\t#%d,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#i%d,(lfpc).l\n\tmove.l\t#i%dn,(lfnx).l' % (num(), i, i))
        p('i%d:' % i + dcw((0x4C01, w)) + '\ni%dn:\tcmp.l\t#1,(lfn).l\n\tbne\tfail' % i)
    ma(0)
    # DBcc.L: an odd displacement
    for c0 in (3, 0, 0x10000, 0x10001, 0xFFFFFFFF):
        # (from $1xxxx: started near the end; the count so far in d3)
        p('\tmove.l\t#$%08X,d1\n\tmoveq\t#0,d3\nq%x:\taddq.l\t#1,d3\n\tcmp.l\t#5,d3\n\tbeq.s\tq%xe' % (c0, c0, c0))
        p(dcw((0x51C9, 'q%x-*-1' % c0)).replace('*-1', '(q%xe-2)+1' % c0) + '\nq%xe:' % c0)
        k = min(5, (c0 + 1) & 0xFFFFFFFF or 5) if c0 != 0xFFFFFFFF else 5
        # d1 = c0 - (decrements); the loop ends by the count or at 5
        dec = 4 if k == 5 else k
        p('\tmove.w\t#%d,d7\n\tcmp.l\t#%d,d3\n\tbne\tfail\n\tcmp.l\t#$%08X,d1\n\tbne\tfail' % (num(), k, (c0 - dec) & 0xFFFFFFFF))
    p('\tmoveq\t#5,d1\n\tmoveq\t#0,d3'); p('qc:\taddq.l\t#1,d3\n\tcmp.l\t#3,d3\n' + dcw((0x57C9, 'qc-(qce-2)+1')) + '\nqce:')   # dbeq.l
    p('\tmove.w\t#%d,d7\n\tcmp.l\t#3,d3\n\tbne\tfail\n\tcmp.l\t#3,d1\n\tbne\tfail' % num())
    p('\tmove.l\t#$10001,d1\n\tmoveq\t#0,d3\nqw:\taddq.l\t#1,d3\n\tdbra\td1,qw')                        # the word form
    p('\tmove.w\t#%d,d7\n\tcmp.l\t#2,d3\n\tbne\tfail\n\tcmp.l\t#$1FFFF,d1\n\tbne\tfail' % num())
    # ADDIW.L, CMPIW.L, EXTUB.L, EXTUW.L: the result and the flags of ADDI.L, CMPI.L, ANDI.L
    def pair(new, old, v, x, e='d1'):
        """the same operation on d1 (or (a0)) both ways, from the same value and flags"""
        k = num()
        for w, r1, r2 in ((new, 'd2', 'd3'), (old, 'd4', 'd5')):
            p('\tmove.l\t#$%08X,d1\n\tlea\t(BUF+60).l,a0\n\tmove.l\td1,(a0)\n\tmove\t#$%02X,ccr' % (v, x)); p(w)
            p('\tmove\tccr,%s\n\tmove.l\t%s,%s' % (r2, e, r1))
        p('\tmove.w\t#%d,d7\n\tand.w\t#$1F,d3\n\tand.w\t#$1F,d5\n\tcmp.l\td2,d4\n\tbne\tfail\n\tcmp.w\td3,d5\n\tbne\tfail' % k)
    VS = [0, 1, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0x00123456, 0xFFFF8001, 0x12340000, 0x000000FF]
    for i, v in enumerate(VS):
        for j, c1 in enumerate([1, 0x7FFF, 0x8001, 0xFFFF, 0]):
            s32 = sx(c1, 16) & 0xFFFFFFFF; x = [0, 0x1F, 0x10, 0x0F][(i + j) % 4]
            pair(dcw((0x06C1, c1), 'addiw.l'), '\tdc.w\t$0681,$%04X,$%04X' % (s32 >> 16, c1), v, x)
            pair(dcw((0x4E01, c1), 'cmpiw.l'), '\tdc.w\t$0C81,$%04X,$%04X' % (s32 >> 16, c1), v, x)
            if j == 0:
                pair(dcw((0x06D0, c1), 'addiw.l (a0)'), '\tdc.w\t$0690,$%04X,$%04X' % (s32 >> 16, c1), v, x, '(a0)')
                pair(dcw((0x4E10, c1), 'cmpiw.l (a0)'), '\tdc.w\t$0C90,$%04X,$%04X' % (s32 >> 16, c1), v, x, '(a0)')
        pair(dcw((0x4BC1,), 'extub.l'), '\tdc.w\t$0281,$0000,$00FF', v, 0x1F)
        pair(dcw((0x4DC1,), 'extuw.l'), '\tdc.w\t$0281,$0000,$FFFF', v, 0x0F)
    # MOVE16 from and to any address: 16 bytes, none beside them.  The 68080's general form, and the 68040's five:
    # aligned and unaligned ones in turn (the core changes routine)
    def m16(so, do, w, sinc=16, dinc=16):
        k = num(); src, dst = 'BUF+128+%d' % so, 'BUF+176+%d' % do
        p('\tlea\t(BUF+128).l,a0\n\tmoveq\t#0,d0\nma%d:\tmove.b\td0,(a0)+\n\taddq.b\t#7,d0\n\tcmp.l\t#BUF+160,a0\n\tbne.s\tma%d' % (k, k))
        p('\tmoveq\t#11,d0\nmb%d:\tmove.l\t#$EEEEEEEE,(a0)+\n\tdbra\td0,mb%d' % (k, k))
        p('\tlea\t(%s).l,a0\n\tlea\t(%s).l,a1\n\tmove\t#$15,ccr' % (src, dst))
        p('\tdc.w\t$%04X' % w[0] + ('\n\tdc.w\t$%04X' % w[1] if len(w) > 1 else '\n\tdc.l\t%s' % (dst if w[0] & 8 == 0 else src)))
        p('\tmove\tccr,d1\n\tmove.w\t#%d,d7\n\tcmp.w\t#$15,d1\n\tbne\tfail\n\tcmp.l\t#%s+%d,a0\n\tbne\tfail\n\tcmp.l\t#%s+%d,a1\n\tbne\tfail' % (k, src, sinc, dst, dinc))
        p('\tmoveq\t#%d,d0\n\tlea\t(%s).l,a1\n\tcmp.b\t#$EE,-1(a1)\n\tbne\tfail' % (so * 7, dst))
        p('\tmoveq\t#15,d1\nmc%d:\tcmp.b\t(a1)+,d0\n\tbne\tfail\n\taddq.b\t#7,d0\n\tdbra\td1,mc%d\n\tcmp.b\t#$EE,(a1)\n\tbne\tfail' % (k, k))
    for so in range(4):
        for do in range(4):
            m16(so, do, (0x0ED8, 0x5419))
    for so, do in [(0, 0), (1, 0), (0, 0), (0, 0), (0, 3), (2, 2), (3, 1), (0, 0), (0, 8), (0, 0), (12, 0), (15, 15), (0, 0)]:
        m16(so, do, (0xF620, 0x9000))
    for w, si, di in [(0xF600, 16, 0), (0xF609, 0, 16), (0xF610, 0, 0), (0xF619, 0, 0)]:     # (a0)+,abs  abs,(a1)+  (a0),abs  abs,(a1)
        for so, do in [(0, 0), (0, 5), (7, 0), (4, 8), (0, 0)]:
            m16(so, do, (w,), si, di)
    p('\tmove.l\t#0,(BUF+128).l\n\tlea\t(BUF+130).l,a2'); p(dcw((0xF622, 0xA000), 'move16 (a2)+,(a2)+'))
    p('\tmove.w\t#%d,d7\n\tcmp.l\t#BUF+146,a2\n\tbne\tfail' % num())
    p('\tlea\t(BUF+128).l,a2'); p(dcw((0x0EDA, 0x541A), 'move16 (a2)+,(a2)+'))      # one register: 16 once
    p('\tmove.w\t#%d,d7\n\tcmp.l\t#BUF+144,a2\n\tbne\tfail' % num())
    # CAS.L, whose operation word it shares, and the forms that are not here
    p('\tlea\t(BUF+60).l,a0\n\tmove.l\t#5,(a0)\n\tmoveq\t#5,d1\n\tmoveq\t#9,d2\n\tcas.l\td1,d2,(a0)+\n\tmove.w\t#%d,d7\n\tcmp.l\t#9,(BUF+60).l\n\tbne\tfail\n\tcmp.l\t#BUF+64,a0\n\tbne\tfail' % num())
    p('\tmove.l\t($F2E8).l,d0\n\tbtst\t#17,d0\n\tbne\tk128')          # (with the 128-bit AMMX some are VMOVE16: t_v128_cas)
    for i, w in enumerate([(0x0ED0, 0x5419), (0x0ED8, 0x5411), (0x0ED8, 0x5519), (0x0ED8, 0x5459)]):
        p('\tmove.w\t#%d,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#k%d,(lfpc).l\n\tmove.l\t#k%dn,(lfnx).l' % (num(), i, i))
        p('k%d:' % i + dcw(w) + '\nk%dn:\tcmp.l\t#1,(lfn).l\n\tbne\tfail' % i)
    p('k128:')
    p('\tmove.l\t#$0000C040,d0\n\tmovec\td0,dtt0')          # cache-inhibited: every access on the bus
    # ... and in MOVE16's first store (to $F140): starts again
    p('\tclr.l\t(ben).l\n\tlea\t(BUF+128).l,a0\n\tlea\t($F140).l,a1\n\tmove.w\t#1,($F146-4).l')
    p(dcw((0x0ED8, 0x5419), 'move16, a fault in it'))
    p('\tnop\n\tmove.w\t#%d,d7\n\tcmp.l\t#1,(ben).l\n\tbne\tfail\n\tcmp.l\t#BUF+144,a0\n\tbne\tfail\n\tcmp.l\t#$F150,a1\n\tbne\tfail' % num())
    p('\tclr.l\t(ben).l\n\tlea\t(BUF+129).l,a0\n\tlea\t($F140).l,a1\n\tmove.w\t#1,($F146-4).l')
    p(dcw((0xF620, 0x9000), 'the 68040 form from an odd address: refetched, then the fault, then again'))
    p('\tnop\n\tmove.w\t#%d,d7\n\tcmp.l\t#1,(ben).l\n\tbne\tfail\n\tcmp.l\t#BUF+145,a0\n\tbne\tfail\n\tcmp.l\t#$F150,a1\n\tbne\tfail' % num())


def d_ammx(p, num, ldr, chk, chkm, X):
    # the PRM's printed examples (<vea>, b, [old d], op, result), copied
    # from its pages; register numbers of all three banks
    PRM = [
        ('pand', '12FF12FF00FF00FF', '1212FFFF0000FFFF', '12121 2FF000000FF'),
        ('pandn', '12FF12FF00FF00FF', '1212FFFF0000FFFF', '0000ED000000FF00'),
        ('peor', '12FF12FF00FF00FF', '1212FFFF0000FFFF', '00EDED0000FFFF00'),
        ('por', '12FF12FF00FF00FF', '1212FFFF0000FFFF', '12FFFFFF00FFFFFF'),
        ('paddb', '0123456789ABCDEF', 'FC12FF02FF050012', 'FD35446988B0CD01'),
        ('paddusb', '0123456789ABCDEF', 'FC12FF02FF050012', 'FD35FF69FFB0CDFF'),
        ('paddusw', '0123456789ABCDEF', 'FC12FF02FF050012', 'FD35FFFFFFFFCE01'),
        ('psubb', '0123456789AB0412', '04120102FF050123', '03EFBC9B765AFD11'),
        ('psubusb', '0123456789AB0412', '04120102FF050123', '0300000076000011'),
        ('psubusw', '0123456789AB0412', '04120102FF050123', '02EF0000755A0000'),
        ('pavgb', '0123456740506070', '005365E8416282A3', '013B55A84159718A'),
        ('pminub', '0123456740506070', '005365E8416282A3', '0023456740506070'),
        ('pminsb', '0123456740506070', '005365E8416282A3', '002345E8405082A3'),
        ('pmaxub', '0123456740506070', '005365E8416282A3', '015365E8416282A3'),
        ('pmaxsb', '0123456740506070', '005365E8416282A3', '0153656741626070'),
        ('pcmpgtb', '01050304FF007 0FF', '050103FF04708002', 'FF000000FFFF00FF'),
        ('pmulh', '000200200200FFFF', '1234123412341234', '000000020024FFFF'),
        ('pmull', '000200200200FFFF', '1234123412341234', '246846806800EDCC'),
        ('pmul88', '000200200200FFFF', '1234123412341234', '002402462468FFED'),
        ('c2p', 'FE00000000000007', '0000000000000000', '8080808080818101'),
        ('bsel', '0123456789ABCDEF', '000FFFC000CFFFF0', '555345555 59BCDE5'),
    ]
    trip = [(0, 1, 2), (8, 9, 10), (3, 16, 25), (31, 4, 5), (17, 30, 6), (7, 7, 24)]
    for i, (op, a, b, r) in enumerate(PRM):
        a, b, r = X(a), X(b), X(r)
        for j, (ra, rb, rd) in enumerate(trip[:5]):
            if (i + j) % 2 and j > 1:
                continue
            ldr(ra, a); ldr(rb, b); ldr(rd, 0x5555555555555555)
            p(dcw(enc(op, rea(ra), 0 if op == 'c2p' else rb, rd), op))
            chk(rd, r)
            chk(ra, a); chk(rb, b)
    # VPERM: the PRM's example, in every bank; then d = a, d = b, a = b
    A8, B8 = 0x0011223344556677, 0x8899AABBCCDDEEFF
    for ra, rb, rd in trip + [(3, 12, 3), (28, 2, 2), (9, 9, 0), (1, 1, 1)]:
        ldr(ra, A8); ldr(rb, B8); ldr(rd, B8 if rd == rb else A8 if rd == ra else 0)
        x = B8 if ra == rb else A8
        p(dcw(vperm(0x3210AB78, ra, rb, rd), 'vperm')); chk(rd, perm(0x3210AB78, x, B8))
    # LOAD through every EA mode (data at BUF)
    p('\tlea\t(BUF).l,a0\n\tmove.l\t#$01234567,8(a0)\n\tmove.l\t#$89ABCDEF,12(a0)\n\tmove.l\t#BUF+8,16(a0)')
    p('\tmove.l\ta0,a4\n\tmoveq\t#4,d3')
    V = 0x0123456789ABCDEF
    for k, (ea, ext, pre, post) in enumerate([
            ((2, 0), [], 'lea\t(BUF+8).l,a0', 'BUF+8'), ((3, 0), [], 'lea\t(BUF+8).l,a0', 'BUF+16'),
            ((4, 0), [], 'lea\t(BUF+16).l,a0', 'BUF+8'), ((5, 0), [0xFFFC], 'lea\t(BUF+12).l,a0', 'BUF+12'),
            ((6, 0), [0x3A04 & 0xF9FF], 'lea\t(BUF).l,a0', 'BUF'),              # 4(a0,d3.l)
            ((6, 0), [0x3C00], 'lea\t(BUF-8).l,a0', 'BUF-8'),                    # 0(a0,d3.l*4)
            ((6, 0), [0x0170 - 0x10 - 0x10 + 0x10 & 0, ], None, None),
            ((7, 0), [0x00C0], 'move.l\t(BUF+8).l,($00C0).w\n\tmove.l\t(BUF+12).l,($00C4).w', None), ((7, 1), [0x0000, 'BUF+8'], None, None),
            ((3, 7), [], 'move.l\ta7,a5\n\tlea\t(BUF+8).l,a7', None)]):
        if ext == [0]:
            continue
        if pre: p('\t' + pre)
        rd = [2, 11, 20, 29, 5, 14, 23, 26, 1, 0][k]
        ldr(rd, 0)
        p(dcw(enc('load', ea + (0,), 0, rd) + tuple(ext), 'load %s mode %d.%d' % (REGN[rd], *ea)))
        if ea == (3, 7):
            p('\tmove.l\ta7,a0\n\tmove.l\ta5,a7')
            post = 'BUF+16'
        chk(rd, V)
        if post:
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#%s,a0\n\tbne\tfail' % (num(), post))
    # memory indirect, full format: ([16,a0]) and ([16,a0],-8), od word
    p('\tlea\t(BUF).l,a0')
    p(dcw(enc('load', (6, 0, 0), 0, 12) + (0x0161, 0x0010), 'load ([16,a0]),e4')); chk(12, V)
    p('\taddq.l\t#8,16(a0)')
    p(dcw(enc('bsel', (6, 0, 0), 12, 13) + (0x0162, 0x0010, 0xFFF8), 'bsel ([16,a0],-8),e4,e5'))
    # (e5 is what the LOAD loop left: 0 where the mask is 0)
    p('\tsubq.l\t#8,16(a0)')
    ldr(13, 0)
    p(dcw(enc('bsel', (6, 0, 0), 12, 13) + (0x0161, 0x0010), 'bsel ([16,a0]),e4,e5')); chk(13, V)
    # PC-relative: d16(pc), d8(pc,d3.l*2)
    p('\tbra.s\tpc1\n\tcnop\t0,8\npcd:'); p(dcq(0xCAFEBABE12345678)); p('pc1:')
    p(dcw(enc('load', (7, 2, 0), 0, 30) + ('pcd-*-2',), 'load pcd(pc)').replace('pcd-*-2', 'pcd-(pc1+4)')); chk(30, 0xCAFEBABE12345678)
    p('pc2:' + dcw(enc('paddb', (7, 3, 0), 30, 30) + ('$3A00+((pcd-8-(pc2+4))&$FF)',), 'paddb pcd-8(pc,d3.l*2)'))
    chk(30, alu('paddb', 0xCAFEBABE12345678, 0xCAFEBABE12345678, 0))
    # immediates
    p(dcw(enc('load', (7, 4, 1), 0, 1) + (0x1234,), 'load.w #$1234,d1')); chk(1, 0x1234123412341234)
    p(dcw(enc('paddw', (7, 4, 1), 1, 9) + (0xFFFF,), 'paddw.w #-1,d1,e1')); chk(9, 0x1233123312331233)
    p(dcw(enc('bsel', (7, 4, 1), 9, 1) + (0xFFFF,), 'bsel.w #-1,e1,d1')); chk(1, 0x1237123712371237)
    p(dcw(enc('bsel', (7, 4, 0), 9, 1) + tuple(qw(0)), 'bsel #0,e1,d1')); chk(1, 0x0004000400040004)
    # the stores: the PRM's examples, over $EE bytes, aligned and not
    E = 0xEEEEEEEEEEEEEEEE
    S = 0x1122334455667788
    ST = [('store', S, 0, '1122334455667788'), ('storec', S, 0xFFFFFFFF00000003, '112233EEEEEEEEEE'),
          ('storec', S, 0xFFFFFFFF, 'EEEEEEEEEEEEEEEE'), ('storec', S, 0, 'EEEEEEEEEEEEEEEE'),
          ('storec', S, 8, '1122334455667788'), ('storec', S, 0x7FFFFFF0, '1122334455667788'),
          ('storeilm', S, X('0101000101000001'), 'EEEE33EEEE6677EE'),
          ('storem', S, 0x7C, 'EE2233445566EEEE')]
    F = X('F81F003412008765')
    for k, (op, bv, dv, r) in enumerate(ST + [('storem3', F, m, x) for m, x in enumerate(
            ['F81F0034EEEEEEEE', 'F81FEE3412EE8765', 'EEEE003412008765', 'EEEE00341200EEEE'])]):
        for off in (0, 1, 2, 4, 9, 14):
            rb, rd = trip[(k + off) % 5][:2]
            ldr(rb, bv)
            if op == 'storem3': rd = dv
            elif op == 'store': rd = 0
            else: ldr(rd, dv)
            p('\tlea\t(BUF+32).l,a0\n\tmoveq\t#%d,d7\n\tmove.l\t#$EEEEEEEE,d6\n.l\\@:'.replace('.l\\@', 'f%d_%d' % (k, off)) % 11)
            p('\tmove.l\td6,(a0)+\n\tdbra\td7,f%d_%d' % (k, off))
            if rb == 6 or rd == 6 or rb == 7: assert False
            p('\tlea\t(BUF+40+%d).l,a0' % off)
            mode = [(2, 0), (3, 0), (4, 0), (5, 0)][(k + off) % 4]
            if mode[0] == 4: p('\taddq.l\t#8,a0')
            p(dcw(enc(op, mode + (0,), rb, rd) + ((0,) if mode[0] == 5 else ()), '%s %s' % (op, REGN[rb])))
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#BUF+40+%d,a0\n\tbne\tfail' % (num(), off + (8 if mode[0] == 3 else 0)))
            if mode[0] == 3: p('\tsubq.l\t#8,a0')
            chkm('a0', X(r))
            p('\tcmp.l\t#$EEEEEEEE,-4(a0)\n\tbne\tfail\n\tcmp.l\t#$EEEEEEEE,8(a0)\n\tbne\tfail')
    # to a register: no mask
    for op in STORES:
        ldr(8, S); ldr(3, 0); ldr(18, 5)
        p(dcw(enc(op, rea(18), 8, 0 if op == 'store' else 3), op + ' e0,e10')); chk(18, S)
        p(dcw(enc(op, rea(5), 8, 0 if op == 'store' else 3), op + ' e0,d5')); chk(5, S)
    # not in the subset, or an EA it does not take: line F, at its address
    bad = [(0xFE90, 0x1101, 'loadi, B'), (0xFE10, 0x4101, 'splatb'), (0xFE50, 0x1104, 'storei, D'), (0xFE00, 0x0128 | 0x1000, 'c2p, b'), (0xFE50, 0x1226, 'storem3, D'), (0xFE01, 0x0202, 'transhi d1-d4'),
           (0xFE02, 0x0203, 'translo d2-d5'), (0xFE00, 0x0302, 'transhi to d3:d4'), (0xFE00, 0x1202, 'transhi, b'), (0xFE80, 0x0203, 'translo, B'),
           (0xFE10, 0x0202, 'transhi (a0)'), (0xFE3C, 0x0203, 'translo #'), (0xFE3C, 0x1206, 'packuswb to #'), (0xFF3C, 0x1207, 'pack3216 to #.w'),
           (0xFE3A, 0x1206, 'packuswb d16(pc)'), (0xFE00, 0x131D, 'bflyw to d3:d4'), (0xFE00, 0x131C, 'bflyb to d3:d4'),
           (0xFE00, 0x031E, 'unpack1632 to d3:d4'), (0xFE00, 0x121E, 'unpack1632, b'), (0xFE80, 0x021E, 'unpack1632, B'), (0xFE10, 0x121F, 'free'), (0xFE10, 0x120D, 'free'), (0xFE10, 0x120E, 'pabsb'),
           (0xFE3F, 0x1210, 'vperm bit 4'), (0xFE3D, 0x1210, 'mode 7.5'), (0xFE01, 0x062A, 'minterm d1-d4'), (0xFE10, 0x062A, 'minterm (a0)'), (0xFE00, 0x162A, 'minterm, b'),
           (0xFE10, 0x123A, 'free'), (0xFE10, 0x123E, 'tex'), (0xFE10, 0x1290, 'bit 7'), (0xFE10, 0x125C, 'opcode 5C'),
           (0xFF3A, 0x1210, 'd16(pc), A set'), (0xFF38, 0x1004, 'store abs.w, A set'), (0xFE3A, 0x1004, 'store d16(pc)'),
           (0xFF39, 0x1210, 'abs.l, A set')]
    for i, (w0, w1, nm) in enumerate(bad):
        ldr(2, V)
        p('\tlea\t(BUF+8).l,a0\n\tmove.w\t#%d,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#b%d,(lfpc).l\n\tmove.l\t#b%dn,(lfnx).l' % (num(), i, i))
        p('b%d:' % i + dcw((w0, w1), nm))
        p('b%dn:\tcmp.l\t#1,(lfn).l\n\tbne\tfail\n\tcmp.l\t#BUF+8,a0\n\tbne\tfail' % i)
        chk(2, V)
    # a bus error on the second long word ($F140, armed by $F142): the
    # instruction starts again, An and the registers moved once
    p('\tmove.l\t#$0000C040,d0\n\tmovec\td0,dtt0')          # cache-inhibited: every access on the bus
    for i, (op, mode, rb, rd) in enumerate([('load', 3, 0, 9), ('paddb', 4, 9, 2), ('bsel', 3, 9, 9), ('store', 3, 9, 0),
                                            ('storem3', 4, 9, 3), ('store', 4, 16, 0)]):
        ldr(9, S); ldr(2, V); ldr(16, V)
        p('\tclr.l\t(ben).l\n\tmove.l\t#$0F0E0D0C,($F13C).l\n\tmove.w\t#1,($F146-4).l')
        p('\tlea\t($F13C+%d).l,a0' % (8 if mode == 4 else 0))
        p(dcw(enc(op, (mode, 0, 0), rb, rd), op + ', a fault in it'))
        p('\tnop\n\tmove.w\t#%d,d7\n\tcmp.l\t#1,(ben).l\n\tbne\tfail\n\tcmp.l\t#$F13C+%d,a0\n\tbne\tfail'
          % (num(), 0 if mode == 4 else 8))
        p('\tlea\t(BUF).l,a1\n\tmove.l\t($F13C).l,(a1)\n\tmove.l\t($F140).l,4(a1)')
        if op in ('load', 'paddb', 'bsel'):
            p(dcw(enc('load', (2, 1, 0), 0, 16), 'load (a1),e8'))
            if op == 'paddb':
                ldr(10, S); p(dcw(enc('psubb', rea(10), 2, 2))); p(dcw(enc('peor', rea(16), 2, 2))); chk(2, 0)
            elif op == 'load':
                p(dcw(enc('peor', rea(16), 9, 9))); chk(9, 0)
            else:                                     # (<vea> & S) | (S & ~S)
                p(dcw(enc('load', (7, 4, 0), 0, 10) + tuple(qw(S))))
                p(dcw(enc('pand', rea(16), 10, 16))); p(dcw(enc('peor', rea(16), 9, 9))); chk(9, 0)
        elif op == 'store':
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#$%08X,(a1)\n\tbne\tfail' % (num(), (S if rb == 9 else V) >> 32))
        else:
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#$%08X,(a1)\n\tbne\tfail' % (num(), S >> 32))


def d_two(p, num, ldr, chk, chkm):
    """packs, and the instructions with two results"""
    X = lambda s: int(s.replace(' ', ''), 16)
    A, B, C, D = 0x8001020304050607, 0xF0E9DACBBCAD9E8F, 0x7FFF8000FFFF0001, 0x00FF010000807F00
    def chks(*l):
        """registers = values; all stored first (d7 may be one of them)"""
        p('\tlea\t(RES).l,a6')
        for r, _ in l: p(dcw(enc('store', (3, 6, 0), r, 0), 'store %s,(a6)+' % REGN[r]))
        p('\tlea\t(RES).l,a6')
        for _, v in l: chkm('a6', v); p('\taddq.l\t#8,a6')
    # the PRM's examples (BFLYB's are bytes: the word values are worked out by hand)
    for i, (op, b, d, r) in enumerate([('packuswb', 'F80007E000FE0012', '0001000200034567', '00FFFE12010203FF'),
                                       ('pack3216', '12FF0000A500FF00', '34FF00FF560000FF', 'F80007E0F81F001F'),
                                       ('pack3216', '00F7FBF700080408', '00070307FF123456', 'F7DE0821000011AA')]):
        b, d, r = X(b), X(d), X(r)
        for rb, rd, rv in ((0, 1, 2), (12, 7, 25), (30, 17, 3), (5, 5, 9), (16, 4, 4), (6, 20, 6), (8, 9, 14)):
            ldr(rv, A); ldr(rd, d); ldr(rb, b)
            x, y = (b, b) if rb == rd else (b, d)
            p(dcw(enc(op, rea(rv), rb, rd), op)); chks((rv, pack(op, x, y) if rb == rd else r), *(((rb, x), (rd, y)) if rv not in (rb, rd) else ()))
        for k, off in enumerate((0, 1, 2, 4, 9, 14, 6, 3)):
            rb, rd = [(0, 1), (12, 5), (2, 20), (17, 29)][k % 4]
            mode = [(2, 0), (3, 0), (4, 0), (5, 0), (6, 0)][k % 5]
            ldr(rb, b); ldr(rd, d)
            p('\tlea\t(BUF+32).l,a0\n\tmoveq\t#11,d7\ntw%d_%d:\tmove.l\t#$EEEEEEEE,(a0)+\n\tdbra\td7,tw%d_%d' % (i, k, i, k))
            p('\tmoveq\t#4,d3\n\tlea\t(BUF+40+%d).l,a0' % (off + {4: 8, 5: 4, 6: -11}.get(mode[0], 0)))
            p(dcw(enc(op, mode + (0,), rb, rd) + {5: (0xFFFC,), 6: (0x3203,)}.get(mode[0], ()), op))    # -4(a0), 3(a0,d3.w*2)
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#BUF+40+%d,a0\n\tbne\tfail' % (num(), off + {3: 8, 5: 4, 6: -11}.get(mode[0], 0)))
            p('\tlea\t(BUF+40+%d).l,a0' % off); chkm('a0', r)
            p('\tcmp.l\t#$EEEEEEEE,-4(a0)\n\tbne\tfail\n\tcmp.l\t#$EEEEEEEE,8(a0)\n\tbne\tfail')
    # BFLYW: registers (every bank, the pair on a source), memory, immediates
    a, b, s, t = X('0001FFFF7FFF1234'), X('0002000100018000'), X('0003000080009234'), X('0001000280026DCC')
    for ra, rb, rd in ((0, 1, 2), (8, 17, 30), (25, 6, 10), (4, 9, 4), (5, 9, 4), (9, 20, 20), (9, 21, 20), (16, 17, 16), (17, 16, 16)):
        ldr(rd, C); ldr(rd + 1, C); ldr(rb, b); ldr(ra, a)
        p(dcw(enc('bflyw', rea(ra), rb, rd), 'bflyw')); chks((rd, s), (rd + 1, t), *((r, v) for r, v in ((ra, a), (rb, b)) if r | 1 != rd + 1))
    ldr(3, b); p(dcw(enc('bflyw', rea(3), 3, 2), 'bflyw d3,d3,d2:d3')); chk(2, alu('paddw', b, b, 0)); chk(3, 0)
    ldr(9, b); p(dcw(enc('bflyw', (7, 4, 0), 9, 6) + tuple(qw(a)), 'bflyw #')); chks((6, s), (7, t))
    p(dcw(enc('bflyw', (7, 4, 1), 9, 26) + (0x7FFF,), 'bflyw.w #'))
    chks((26, X('800180008000FFFF')), (27, X('8003800280020001')))
    U, u, v = X('F80007E0F81F001F'), X('00FF00000000FF00'), X('00FF00FF000000FF')             # the PRM's example
    W = X('08210400FFFF8410')
    for ra, rd in ((0, 2), (13, 22), (30, 4), (2, 2), (11, 10), (3, 2)):
        ldr(rd, C); ldr(rd + 1, C); ldr(ra, U); p(dcw(enc('unpack1632', rea(ra), 0, rd), 'unpack1632')); chks((rd, u), (rd + 1, v))
        ldr(ra, W); p(dcw(enc('unpack1632', rea(ra), 0, rd), 'unpack1632')); chks((rd, X('0008040800008200')), (rd + 1, X('00FFFFFF00848284')))
    p(dcw(enc('unpack1632', (7, 4, 0), 0, 12) + tuple(qw(U)), 'unpack1632 #')); chks((12, u), (13, v))
    p(dcw(enc('unpack1632', (7, 4, 1), 0, 0) + (0x001F,), 'unpack1632.w #')); chks((0, X('000000FF000000FF')), (1, X('000000FF000000FF')))
    for k, off in enumerate((0, 1, 2, 7, 12)):
        for op, q, r in (('bflyw', a, (s, t)), ('unpack1632', U, (u, v))):
            mode = [(3, 0), (4, 0), (2, 0), (5, 0), (3, 0)][k]; rd = (2, 18, 4, 28, 0)[k]
            ldr(9, b); p('\tlea\t(BUF+%d).l,a0\n\tmove.l\t#$%08X,(a0)\n\tmove.l\t#$%08X,4(a0)' % (off, q >> 32, q & 0xFFFFFFFF))
            if mode[0] == 4: p('\taddq.l\t#8,a0')
            if mode[0] == 5: p('\tsubq.l\t#5,a0')
            p(dcw(enc(op, mode + (0,), 9 if op == 'bflyw' else 0, rd) + ((5,) if mode[0] == 5 else ()), op))
            p('\tmove.w\t#%d,d7\n\tcmp.l\t#BUF+%d,a0\n\tbne\tfail' % (num(), off + {3: 8, 5: -5}.get(mode[0], 0)))
            chks((rd, r[0]), (rd + 1, r[1]))
    # TRANS: every group, the pair elsewhere or on the group (all read before a write)
    T = [A, B, C, D]
    for g in range(0, 32, 4):
        for op in TRANS:
            for rd in ((g + 6) % 32, g, g + 2):
                for i in range(4): ldr(g + i, T[i])
                p(dcw(enc(op, rea(g), 0, rd), op)); r = two(op, T)
                chks((rd, r[0]), (rd + 1, r[1]), *((g + i, T[i]) for i in range(4) if (g + i) | 1 != rd + 1))
    for i in range(4): ldr(i, X('8899AABB%08X' % (0x00112233 + 0x44444444 * i)))              # the PRM's example (LO)
    p(dcw(enc('translo', rea(0), 0, 6), 'translo d0-d3,d6:d7')); chks((6, X('00114455 8899CCDD')), (7, X('22336677AABBEEFF')))
    # results used by the next instruction, integer and AMMX
    ldr(0, a); ldr(1, b); p(dcw(enc('bflyw', rea(0), 1, 2))); p(dcw(enc('bflyw', rea(3), 2, 4))); chk(4, alu('paddw', s, t, 0)); chk(5, alu('psubw', t, s, 0))
    ldr(0, a); ldr(1, b); p('\tmoveq\t#0,d6\n' + dcw(enc('bflyw', rea(0), 1, 2)) + '\n\tadd.l\td3,d6')
    p('\tmove.w\t#%d,d7\n\tcmp.l\t#$%08X,d6\n\tbne\tfail' % (num(), t & 0xFFFFFFFF))
    ldr(0, a); ldr(1, b); p('\tmoveq\t#1,d1\n\tadd.l\td1,d1\n' + dcw(enc('packuswb', rea(6), 0, 1))); chk(6, pack('packuswb', a, b >> 32 << 32 | 2))
    # a bus error on the second long word: everything starts again, An moves once
    p('\tmove.l\t#$0000C040,d0\n\tmovec\td0,dtt0')          # cache-inhibited: every access on the bus
    for op, mode in [(op, m) for op in PAIRS + PACKS for m in (3, 4)]:
        ldr(9, b); ldr(16, a)
        p('\tclr.l\t(ben).l\n\tmove.l\t#$0F0E0D0C,($F13C).l\n\tmove.w\t#1,($F146-4).l\n\tlea\t($F13C+%d).l,a0' % (8 if mode == 4 else 0))
        p(dcw(enc(op, (mode, 0, 0), 9 * (op != 'unpack1632'), 16 if op in PACKS else 4), op + ', a fault in it'))
        p('\tnop\n\tmove.w\t#%d,d7\n\tcmp.l\t#1,(ben).l\n\tbne\tfail\n\tcmp.l\t#$F13C+%d,a0\n\tbne\tfail' % (num(), 0 if mode == 4 else 8))
        p('\tlea\t(BUF).l,a1\n\tmove.l\t($F13C).l,(a1)\n\tmove.l\t($F140).l,4(a1)')
        if op in PACKS: p('\tmove.w\t#%d,d7\n\tcmp.l\t#$%08X,(a1)\n\tbne\tfail' % (num(), pack(op, b, a) >> 32))
        else:                                       # the same without a fault
            p(dcw(enc(op, (2, 1, 0), 9 * (op != 'unpack1632'), 20)))
            for i in (0, 1): p(dcw(enc('peor', rea(4 + i), 20 + i, 20 + i))); chk(20 + i, 0)


def directed(kind='dir'):
    x080 = kind == 'int'
    o = [HEAD % kind]
    p = o.append
    n = [0]

    def num():
        n[0] += 1
        return n[0]

    def ldr(r, v):
        p(dcw(enc('load', (7, 4, 0), 0, r) + tuple(qw(v)), 'load #,%s' % REGN[r]))

    def chk(r, v):
        """register r = v"""
        p('\tlea\t(RES).l,a6')
        p(dcw(enc('store', (2, 6, 0), r, 0), 'store %s,(a6)' % REGN[r]))
        chkm('a6', v)

    def chkm(an, v):
        k = num()
        p('\tmove.w\t#%d,d7' % k)
        p('\tcmp.l\t#$%08X,(%s)\n\tbne\tfail\n\tcmp.l\t#$%08X,4(%s)\n\tbne\tfail' % (v >> 32, an, v & 0xFFFFFFFF, an))

    p('start:\tmove.l\t#$80008000,d0\n\tmovec\td0,cacr')
    p('\tlea\t(RES).l,a0\n\tmove.l\t($F2E8).l,d0\n\tbtst\t#3,d0\n\tbne\thave')
    # without the unit: the first word is an unimplemented line F word
    p('\tmoveq\t#1,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#t0,(lfpc).l\n\tmove.l\t#t0n,(lfnx).l')
    p('t0:' + dcw(enc('load', (2, 0, 0), 0, 1)))
    p('t0n:\tcmp.l\t#1,(lfn).l\n\tbne\tfail')
    if x080:                                        # ... and the integer words are illegal
        p('\tmove.l\t#ill,($10).w\n\tcpusha\tdc')
        for i, w in enumerate([(0x06C1, 1), (0x4E01, 1), (0x4BC1, 0x4E71), (0x4DC1, 0x4E71), (0x06F9, 0x4E71), (0x4E39, 0x4E71)]):
            p('\tmoveq\t#%d,d7\n\tclr.l\t(lfn).l\n\tmove.l\t#u%d,(lfpc).l\n\tmove.l\t#u%dn,(lfnx).l' % (i + 2, i, i))
            p('u%d:' % i + dcw(w) + '\nu%dn:\tcmp.l\t#1,(lfn).l\n\tbne\tfail' % i)
    p('\tbra\tpass')
    p('have:')
    X = lambda s: int(s.replace(' ', ''), 16)
    if x080: d_int(p, num)
    elif kind == 'two': d_two(p, num, ldr, chk, chkm)
    else: d_ammx(p, num, ldr, chk, chkm, X)
    p('\tbra\tpass')
    p("""
linef:	addq.l	#1,(lfn).l
	move.l	(lfpc).l,d0
	cmp.l	2(sp),d0
	bne	fail
	cmp.w	#$002C,6(sp)
	bne	fail
	move.l	(lfnx).l,2(sp)
	rte
ill:	addq.l	#1,(lfn).l
	move.l	(lfpc).l,d0
	cmp.l	2(sp),d0
	bne	fail
	cmp.w	#$0010,6(sp)
	bne	fail
	move.l	(lfnx).l,2(sp)
	rte
privv:	addq.l	#1,(lfn).l
	move.l	(lfpc).l,d0
	cmp.l	2(sp),d0
	bne	fail
	or.w	#$2000,(sp)
	move.l	(lfnx).l,2(sp)
	rte
berr:	addq.l	#1,(ben).l
	cmp.l	#1,(ben).l
	bne	unexp
	; the store that failed is done only when the handler has done it (MC68040UM 8.4.6): WB1, its data as on the bus
	tst.b	19(sp)
	bpl.s	.nowb
	movem.l	d0-d1/a0,-(sp)
	move.l	52(sp),a0
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	56(sp),d0
	rol.l	d1,d0			; the first byte is on top
	move.w	30(sp),d1
	and.w	#$60,d1			; SIZE: 0 long, $20 byte, $40 word
	beq.s	.wbl
	swap	d0
	cmp.w	#$40,d1
	beq.s	.wbw
	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.wbe
.wbw:	move.w	d0,(a0)
	bra.s	.wbe
.wbl:	move.l	d0,(a0)
.wbe:	movem.l	(sp)+,d0-d1/a0
.nowb:
	rte
irq2:	bra	unexp
	cnop	0,16
lfn:	dc.l	0
lfpc:	dc.l	0
lfnx:	dc.l	0
ben:	dc.l	0
""" + TAIL)
    return '\n'.join(o)


def rnd(seed, cb):
    R = random.Random(seed)
    o = [HEAD % ('rand %d%s' % (seed, ' cb' if cb else ''))]
    p = o.append
    BL = 128                                        # the memory the blocks use
    r = [R.getrandbits(64) for _ in range(32)]
    mem = [R.getrandbits(8) for _ in range(BL)]
    def corner():
        return R.choice([R.getrandbits(64), join([R.choice([0, 1, 0x7F, 0x80, 0xFF, 0xF8, 0x1F]) for _ in range(8)], 8)])
    p('start:\tmove.l\t#$80008000,d0\n\tmovec\td0,cacr\n\tmove.l\t($F2E8).l,d0\n\tbtst\t#3,d0\n\tbne.s\thave\n\tjmp\tpass\nhave:')
    if cb: p('\tmove.l\t#$0000C020,d0\n\tmovec\td0,dtt0')
    p('\tlea\t(init).l,a0\n\tlea\t(BUF).l,a1\n\tmoveq\t#%d,d0\n.i:\tmove.l\t(a0)+,(a1)+\n\tdbra\td0,.i' % (BL // 4 - 1))
    p('\tlea\t(RES).l,a1\n\tmoveq\t#63,d0\n.r:\tmove.l\t(a0)+,(a1)+\n\tdbra\td0,.r')
    init = [mem[:], r[:]]
    p('\tbsr\treload\n\tmove.w\t#$2000,sr')
    tables = []
    def rd(ad):
        return join(mem[ad:ad + 8], 8)
    lab = [0]
    acc = [0, 0]
    NB = 34
    an = [0] * 8                                    # A0 to A3, B4 to B7
    bl = [R.getrandbits(32) for _ in range(4)]      # B0 to B3
    for i in range(4): p('\tdc.w\t$%04X,$%04X,$%04X\t; movea.l #,b%d' % (0x107C | i << 9, bl[i] >> 16, bl[i] & 0xFFFF, i))
    for blk in range(NB):
        an[:4] = [R.randrange(24, BL - 32) for _ in range(4)]
        for i in range(4):
            if R.random() < .6: an[i] &= ~7
            p('\tlea\t(BUF+%d).l,a%d' % (an[i], i))
        a4 = R.choice([-6, 0, 4, 8]); p('\tmove.w\t#%d,a4' % a4)
        for i in range(4, 8):                        # B4 to B7: addresses; B0 to B3: what LOADI put there
            an[i] = R.randrange(24, BL - 32); p('\tdc.w\t$%04X,0,BUF+%d\t; lea ,b%d' % (0x4179 | i << 9, an[i], i))
        if not cb and R.random() < .7:
            p('\tmove.w\t#%d,($F148).l' % R.randrange(5, 90))
        A5 = [0]; p('\tsuba.l\ta5,a5')               # (a5: LOADI, STOREI)
        def ea(op, st):
            """an EA: (triple, ext words, address or None, value or None, commit)"""
            nop = lambda: None
            k = R.random()
            if k < .45:
                n = R.randrange(32); return rea(n), (), None, n, nop
            if not st and k < .52:
                w = R.getrandbits(16); return (7, 4, 1), (w,), None, join([w] * 4, 16), nop
            if not st and k < .57:
                v = corner(); return (7, 4, 0), tuple(qw(v)), None, v, nop
            i = R.randrange(8); A = i >> 2
            m = R.choice([2, 3, 3, 4, 5, 6, 7])
            if m == 3 and an[i] > BL - 16: m = 2
            if m == 4 and an[i] < 16: m = 2
            if m == 2: return (2, i, A), (), an[i], None, nop
            if m == 3: return (3, i, A), (), an[i], None, lambda: an.__setitem__(i, an[i] + 8)
            if m == 4: return (4, i, A), (), an[i] - 8, None, lambda: an.__setitem__(i, an[i] - 8)
            t = R.randrange(BL - 8)
            if m == 5: return (5, i, A), ((t - an[i]) & 0xFFFF,), t, None, nop
            if m == 6:
                t = max(0, min(BL - 8, an[i] + a4 + R.randrange(-20, 20)))
                return (6, i, A), (0xC000 | (t - an[i] - a4) & 0xFF,), t, None, nop
            return (7, 1, 0), (0, 'BUF+%d' % t), t, None, nop
        def index(live):
            """LOADI or STOREI, its number written right before it or long ago"""
            c = R.randrange(32)
            n = R.choice([R.randrange(8), 13, R.randrange(16, 20), 24 + R.randrange(16), *(R.randrange(40, 64) for _ in range(4))])     # (13: A5)
            k = R.random()
            if k < .4: w = R.getrandbits(16) & ~63 | n; p(dcw(enc('load', (7, 4, 1), 0, c) + (w,), 'load.w #,%s' % REGN[c])); w = join([w] * 4, 16)
            elif k < .8: c &= 7; w = R.randrange(2) * -64 + n; p('\tmoveq\t#%d,d%d' % (w, c)); w = r[c] >> 32 << 32 | w & 0xFFFFFFFF
            else:
                w = r[c]; n = w & 63
                if 8 <= n < 16 and n != 13 or 20 <= n < 24: return
            if R.random() < .3: p('\tmovea.l\td%d,a5' % (c & 7)); a5 = (w if c < 8 else r[c & 7]) & 0xFFFFFFFF
            else: a5 = A5[0]
            st = R.random() < .5
            e, ext, ad, v, com = ea('storei' if st else 'loadi', st)
            p(dcw(enc('storei', e, c, 1) if st else enc('loadi', e, 1, c)) + (',' + ','.join(x if isinstance(x, str) else '$%04X' % x for x in ext) if ext else '')
              + '\t; %s' % ('storei' if st else 'loadi'))
            if not live: return
            r[c] = w; A5[0] = a5
            if st:
                x = r[n] if n < 8 else a5 if n == 13 else bl[n - 16] if n < 20 else 0 if n < 40 else r[n - 32]
                if ad is None: r[v] = x
                else: mem[ad:ad + 8] = lanes(x, 8)
            else:
                x = rd(ad) if ad is not None else (r[v] if e[0] < 2 else v)
                if n < 8: r[n] = x
                elif n == 13: A5[0] = x & 0xFFFFFFFF
                elif n < 20: bl[n - 16] = x & 0xFFFFFFFF
                elif n >= 40: r[n - 32] = x
            com()
        def one(live):
            k = R.random()
            if k < .62:
                if R.random() < .12: return index(live)
                op = R.choice([x for x in OPS if x not in INDEX]) if R.random() < .7 else R.choice(['load', 'store', 'bsel', 'paddw', *PACKS, *TRANS, *PAIRS])
                st = op in STORES + PACKS
                b, d = R.randrange(32), R.randrange(32)
                if op in TRANS + ('minterm',): v = R.randrange(8) * 4; e, ext, ad, com = rea(v), (), None, lambda: None
                else: e, ext, ad, v, com = ea(op, st)
                if op in TRANS + PAIRS: d &= ~1
                if op in TRANS + ('unpack1632', 'minterm'): b = 0
                if op in ('load', 'c2p'): b = 0
                if op == 'store': d = 0
                if op == 'storem3': d &= 15
                p(dcw(enc(op, e, b, d) + ext, '%s %s,%s' % (op, REGN[b], REGN[d])))
                if not live: return
                if op in PACKS:
                    x = pack(op, r[b], r[d])
                    if ad is None: r[v] = x
                    else: mem[ad:ad + 8] = lanes(x, 8)
                elif op in TRANS: r[d], r[d + 1] = two(op, r[v:v + 4])
                elif op == 'minterm': r[d] = minterm(r[v:v + 4])
                elif st:
                    if ad is None: r[v] = r[b]
                    else:
                        ms = mask(op, r[b], r[d], d)
                        for i, x in enumerate(lanes(r[b], 8)):
                            if ms[i]: mem[ad + i] = x
                else:
                    a = rd(ad) if ad is not None else (r[v] if e[0] < 2 else v)
                    if op in PAIRS: r[d], r[d + 1] = two(op, a, r[b])
                    else: r[d] = alu(op, a, r[b], r[d])
                com()
                return
            if k < .67:
                a, b, d, n = R.randrange(32), R.randrange(32), R.randrange(32), R.getrandbits(32)
                p(dcw(vperm(n, a, b, d), 'vperm'))
                if live: r[d] = perm(n, r[a], r[b])
                return
            if k < .74:
                t, sc, A, B, x, y = R.choice([0, 1, 3]), R.choice([0, 0, 1, 3]), R.randrange(2), R.randrange(2), R.randrange(8), R.randrange(8)
                if t == 1: B = 1 - A                  # (doc/ISA.md 8.2)
                if R.random() < .6: e, v, com = ((0, x), ()), r[x] & 0xFFFFFFFF, None
                else:
                    i = R.randrange(4)
                    if R.random() < .5 and an[i] <= BL - 16:
                        e, v = ((3, i), ()), join(mem[an[i]:an[i] + 4], 8)
                        com = lambda: an.__setitem__(i, an[i] + 4)
                    else:
                        ad = R.randrange(BL - 4)
                        e, v, com = ((5, i), ((ad - an[i]) & 0xFFFF,)), join(mem[ad:ad + 4], 8), None
                p(dcw(mac(t, e[0], y, A, B, sc) + e[1], 'mac'))
                if live:
                    macm(acc, t, v, r[y] & 0xFFFFFFFF, A, B, sc)
                    if com: com()
                return
            if k < .77:
                n, x = R.randrange(2), R.randrange(8)
                p(dcw((0x4E7A, x << 12 | 0x81C + n), 'movec acc'))
                if live: r[x] = r[x] >> 32 << 32 | acc[n] >> 8 & 0xFFFFFFFF; acc[n] = 0
                return
            x, y = R.randrange(8), R.randrange(8)
            lx, ly = r[x] & 0xFFFFFFFF, r[y] & 0xFFFFFFFF
            c = R.randrange(9)
            if c == 0:   s, v = 'moveq\t#%d,d%d' % (y - 4, x), y - 4
            elif c == 1: s, v = 'add.l\td%d,d%d' % (y, x), lx + ly
            elif c == 2: s, v = 'move.l\td%d,d%d' % (y, x), ly
            elif c == 3: s, v = 'move.w\td%d,d%d' % (y, x), lx & ~0xFFFF | ly & 0xFFFF
            elif c == 4: s, v = 'swap\td%d' % x, (lx << 16 | lx >> 16)
            elif c == 5: s, v = 'lsl.l\t#%d,d%d' % (y + 1, x), lx << (y + 1)
            elif c == 6: s, v = 'bfextu\td%d{3:%d},d%d' % (y, y + 9, x), (ly << 3 & 0xFFFFFFFF) >> (32 - y - 9)
            elif c == 7:                                  # the AMMX result as an index
                p('\tand.l\t#$78,d%d' % x)
                lx &= 0x78
                p('\tmove.l\t(BUF,d%d.l),d%d' % (x, y))
                if live:
                    r[x] = r[x] >> 32 << 32 | lx
                    r[y] = r[y] >> 32 << 32 | join(mem[lx:lx + 4], 8)
                return
            else:
                t = R.randrange(BL - 4)
                p('\tmove.l\td%d,(BUF+%d).l' % (x, t))
                if live: mem[t:t + 4] = lanes(lx << 32, 8)[:4]
                return
            p('\t' + s)
            if live: r[x] = r[x] >> 32 << 32 | v & 0xFFFFFFFF
        for _ in range(R.randrange(14, 26)):
            if R.random() < .1:
                x = R.randrange(8)
                lab[0] += 1
                bit = R.randrange(32)
                t = (r[x] >> bit) & 1
                p('\tbtst\t#%d,d%d\n\t%s\ts%d' % (bit, x, 'bne' , lab[0]))
                for _ in range(R.randrange(1, 4)): one(not t)
                p('s%d:' % lab[0])
            else:
                one(True)
        for n in range(2):                          # the accumulators, through d0 and d1
            p(dcw((0x4E7A, n << 12 | 0x81C + n))); r[n] = r[n] >> 32 << 32 | acc[n] >> 8 & 0xFFFFFFFF; acc[n] = 0
        # the block's registers and memory against the model's
        p('\tmove.l\t#%d,(blkn).l\n\tcmp.l\t#$%08X,a5\n\tbne\tfaila\n\tlea\t(exp%d).l,a5\n\tbsr\tcheck' % (blk + 1, A5[0], blk))
        for i in range(4):
            p('\tcmp.l\t#BUF+%d,a%d\n\tbne\tfaila' % (an[i], i))
        for i in range(8): p('\tdc.w\t$%04X\t; move.l b%d,d0' % (0x1008 | i, i) + '\n\tcmp.l\t#%s,d0\n\tbne\tfaila' % ('BUF+%d' % an[i] if i > 3 else '$%08X' % bl[i]))
        p(dcw(enc('load', (7, 4, 0), 0, 0) + tuple(qw(r[0]))))
        tables.append((r[:], mem[:]))
        for i in range(32):                        # (new values now and then)
            if R.random() < .15:
                v = corner(); r[i] = v
                p(dcw(enc('load', (7, 4, 0), 0, i) + tuple(qw(v))))
    p('\tmove.w\t#$2700,sr\n\tbra\tpass')
    p('faila:\tmove.l\t(blkn).l,d7\n\tadd.w\t#500,d7\n\tbra\tfail')
    # every register to RES (stores of all three banks), compared with (a5)+
    p('check:\tmove.l\ta6,-(sp)\n\tmove.l\ta0,-(sp)\n\tlea\t(RES).l,a6')
    for i in range(32): p(dcw(enc('store', (3, 6, 0), i, 0)))
    p('\tmove.l\t(blkn).l,d7\n\tlea\t(RES).l,a6\n\tmoveq\t#63,d0\n.c:\tcmp.l\t(a6)+,(a5)+\n\tbne\tfail\n\tdbra\td0,.c')
    p('\tadd.w\t#200,d7\n\tlea\t(BUF).l,a6\n\tmoveq\t#%d,d0\n.m:\tcmp.l\t(a6)+,(a5)+\n\tbne\tfail\n\tdbra\td0,.m' % (BL // 4 - 1))
    p('\tmove.l\t(sp)+,a0\n\tmove.l\t(sp)+,a6')
    p('reload:\tmove.l\ta6,-(sp)\n\tlea\t(RES).l,a6')
    for i in range(32): p(dcw(enc('load', (3, 6, 0), 0, i)))
    p('\tmove.l\t(sp)+,a6\n\trts')
    # the interrupt: uses the unit itself, saving what it uses
    p('irq2:\tmove.w\t#0,($F110).l')
    p(dcw(enc('store', (4, 7, 0), 13, 0))); p(dcw(enc('store', (4, 7, 0), 3, 0)))
    p(dcw(enc('load', (7, 4, 1), 0, 13) + (0x5AA5,))); p(dcw(enc('c2p', rea(13), 0, 3)))
    p(dcw(enc('load', (3, 7, 0), 0, 3))); p(dcw(enc('load', (3, 7, 0), 0, 13)))
    p('\taddq.l\t#1,(irqn).l\n\trte')
    p('linef:\nberr:\tbra\tunexp\n\tcnop\t0,16\nblkn:\tdc.l\t0\nirqn:\tdc.l\t0')
    p('\tcnop\t0,16\ninit:')
    def dump(rr, mm, first):
        ms = [dcq(join(mm[i:i + 8], 8)) for i in range(0, BL, 8)]
        rs = [dcq(v) for v in rr]
        o.extend(ms + rs if first else rs + ms)
    dump(init[1], init[0], True)
    for i, (rr, mm) in enumerate(tables):
        p('exp%d:' % i); dump(rr, mm, False)
    p(TAIL)
    return '\n'.join(o)


def ops():
    """every instruction on 1,000 sets of operands, from registers and from memory: the check sum of its results"""
    R = random.Random(32)
    o = [HEAD % 'ops']
    p = o.append
    def corner():
        v = R.choice([R.getrandbits(64), R.getrandbits(64), join([R.choice([0, 1, 2, 0x7F, 0x80, 0xFE, 0xFF, 0xF8, 0x1F]) for _ in range(8)], 8),
                      join([R.choice([0, 1, 0xFF, 0x100, 0x7FFF, 0x8000, 0xFFFF, 0xF81F]) for _ in range(4)], 16)])
        return v if R.random() < .8 else v >> 32 << 32 | R.randrange(-2, 10) & 0xFFFFFFFF
    T = [[corner() for _ in range(4)] for _ in range(1000)]
    N = [40 + R.randrange(24) for _ in T]              # LOADI, STOREI
    p('start:\tmove.l\t#$80008000,d0\n\tmovec\td0,cacr\n\tmove.l\t($F2E8).l,d0\n\tbtst\t#3,d0\n\tbne.s\thave\n\tjmp\tpass\nhave:\tlea\t(RES).l,a1')
    ALL = list(OPS) + ['vperm']
    for k, op in enumerate(ALL):
        for form in range(1 if op in TRANS + ('minterm', 'vperm') else 2):
            # operands in e0-e3 (d: its old value, and the one behind it); a0: the table; the result to (a1)
            p('; %s\n\tmove.w\t#%d,d7\n\tlea\ttab,a0\n\tlea\tnum,a2\n\tmove.w\t#999,d6\n\tmoveq\t#0,d5' % (op, k * 2 + form + 1))
            p('l%d_%d:' % (k, form))
            for i in range(4): p(dcw(enc('load', (3, 0, 0), 0, 8 + i)))
            st = op in STORES + PACKS + ('storei',)
            x = (3, 1, 0) if st and form else (4, 1, 0) if form else (1, 0, 0) if not st else (1, 3, 0)
            if form and not st: p('\tlea\t-24(a0),a1')
            elif form: p(dcw(enc('store', (2, 1, 0), 8, 0)))
            two_ = 0
            if op == 'vperm': p(dcw(vperm(0xE5D4C3B2, 8, 9, 10)))
            elif op in INDEX:
                p('\tmove.w\t(a2)+,d2')
                if op == 'loadi': p(dcw(enc(op, x, 1, 2)))
                else: p(dcw(enc('store', (4, 7, 0), 9, 0)) + '\n' + dcw(enc('loadi', (3, 7, 0), 1, 2)) + '\n' + dcw(enc(op, x, 2, 1)))
                if op == 'loadi': p(dcw(enc('storei', (4, 7, 0), 2, 1)) + '\n' + dcw(enc('load', (3, 7, 0), 0, 10)))
            else:
                two_ = op in TRANS + PAIRS
                b = 0 if op in TRANS + ('load', 'c2p', 'unpack1632', 'minterm') else 9
                p(dcw(enc(op, x, b, 0 if op == 'store' else 1 if op == 'storem3' else 10), op))
            if form: p('\tlea\t(RES).l,a1')
            res = 11 if st and not form else 10
            if not (st and form): p(dcw(enc('store', (2, 1, 0), res, 0)))
            if two_: p(dcw(enc('store', (5, 1, 0), 11, 0) + (8,)))
            for i in range(4 if two_ else 2): p('\trol.l\t#1,d5\n\tadd.l\t%s(a1),d5' % ('%d' % (4 * i) if i else ''))
            p('\tdbra\td6,l%d_%d' % (k, form))
            c = 0
            for (a, b, d, e), n in zip(T, N):
                if op == 'vperm': v = [perm(0xE5D4C3B2, a, b)]
                elif op in TRANS: v = two(op, (a, b, d, e))
                elif op == 'minterm': v = [minterm((a, b, d, e))]
                elif op in PAIRS: v = two(op, a, b)
                elif op in PACKS: v = [pack(op, b, d)]
                elif op == 'storei': v = [b]
                elif op == 'loadi': v = [a]
                elif op in STORES:
                    ms = mask(op, b, d, 1) if form else [1] * 8
                    v = [join([y if m else z for m, y, z in zip(ms, lanes(b, 8), lanes(a, 8))], 8)]
                else: v = [alu(op, a, b, d)]
                for y in v:
                    for w in (y >> 32, y & 0xFFFFFFFF): c = (c << 1 & 0xFFFFFFFF | c >> 31) + w & 0xFFFFFFFF
            p('\tcmp.l\t#$%08X,d5\n\tbeq.s\tn%d_%d\n\tjmp\tfail\nn%d_%d:' % (c, k, form, k, form))
    p('\tjmp\tpass\nlinef:\nberr:\nirq2:\tjmp\tunexp\n\tcnop\t0,16\nnum:')
    for i in range(0, 1000, 10): p('\tdc.w\t' + ','.join(map(str, N[i:i + 10])))
    p('\tcnop\t0,16\ntab:')
    for t in T: o.extend(dcq(v) for v in t)
    p(TAIL)
    return '\n'.join(o)


def check_enc():
    """enc() against vasm's encodings (names this vasm knows)"""
    import os, subprocess, tempfile
    v = os.environ.get('VASM', 'vasmm68k_mot')
    src, exp = ['\tmachine\tac68080'], []
    R = random.Random(1)
    for op in OPS:
        if op in ('storem3', 'minterm', 'lslq', 'lsrq'): continue      # (names it does not have)
        for _ in range(6):
            b, d, n = R.randrange(32), R.randrange(32), R.randrange(32)
            if op in TRANS:
                n &= ~3; d &= ~1
                src.append('\t%s\t%s-%s,%s:%s' % (op, REGN[n], REGN[n + 3], REGN[d], REGN[d + 1])); exp.append((src[-1], list(enc(op, rea(n), 0, d))))
                continue
            for e, s in ((rea(n), REGN[n]), ((3, n & 7, 0), '(a%d)+' % (n & 7)), ((5, n & 7, 0), '4(a%d)' % (n & 7)),
                         ((3, n & 7, 1), '(b%d)+' % (n & 7)), ((5, n & 7, 1), '4(b%d)' % (n & 7))):
                x = [4] if e[0] == 5 else []
                if op in ('load', 'c2p'): src.append('\t%s\t%s,%s' % (op, s, REGN[d])); w = enc(op, e, 0, d)
                elif op == 'loadi': src.append('\tloadi\t%s,%s' % (s, REGN[d])); w = enc(op, e, 1, d)
                elif op == 'storei': src.append('\tstorei\t%s,%s' % (REGN[b], s)); w = enc(op, e, b, 1)
                elif op in PAIRS:
                    d &= ~1; b *= op != 'unpack1632'
                    src.append('\t%s\t%s,%s%s:%s' % (op, s, REGN[b] + ',' if op != 'unpack1632' else '', REGN[d], REGN[d + 1])); w = enc(op, e, b, d)
                elif op == 'store': src.append('\t%s\t%s,%s' % (op, REGN[b], s)); w = enc(op, e, b, 0)
                elif op in STORES + PACKS: src.append('\t%s\t%s,%s,%s' % (op, REGN[b], REGN[d], s)); w = enc(op, e, b, d)
                else: src.append('\t%s\t%s,%s,%s' % (op, s, REGN[b], REGN[d])); w = enc(op, e, b, d)
                exp.append((src[-1], list(w) + x))
    for _ in range(12):
        a, b, d, n = R.randrange(32), R.randrange(32), R.randrange(32), R.getrandbits(32)
        src.append('\tvperm\t#$%08X,%s,%s,%s' % (n, REGN[a], REGN[b], REGN[d])); exp.append((src[-1], list(vperm(n, a, b, d))))
    with tempfile.TemporaryDirectory() as t:
        open(t + '/a.s', 'w').write('\n'.join(src) + '\n')
        subprocess.run([v, '-quiet', '-Fbin', '-no-opt', '-o', t + '/a.bin', t + '/a.s'], check=True)
        d = open(t + '/a.bin', 'rb').read()
    got = [d[i] << 8 | d[i + 1] for i in range(0, len(d), 2)]
    want = [w for _, ws in exp for w in ws]
    bad = 0; k = 0
    for s, ws in exp:
        g = got[k:k + len(ws)]; k += len(ws)
        if g != ws:
            bad += 1
            if bad < 20: print(s, ['%04x' % x for x in g], ['%04x' % x for x in ws])
    print('enc: %d forms, %d differ from vasm' % (len(exp), bad))
    return bad or len(got) != len(want)


if __name__ == '__main__':
    if sys.argv[1] == 'enc': sys.exit(1 if check_enc() else 0)
    print(ops() if sys.argv[1] == 'ops' else directed(sys.argv[1]) if sys.argv[1] in ('dir', 'int', 'two') else rnd(int(sys.argv[2]), len(sys.argv) > 3))

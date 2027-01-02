#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""FPU registers 8 to 31 (FPU_BANK, T082): writes tb/asm/t_fpbank.s, two operands, and t_fpbank3.s, three.

vasm does not know these instructions: every one is written as words, and run on the small model below, which decodes the words again
(ApolloKnowledgeBase prm/integer/bank.md, prm/fpu-unit.md; doc/ISA.md 8.24).  The rest of both programs: tb/tools/t_fpbank.in.
"""
import math, os, random
from fractions import Fraction as F

HERE = os.path.dirname(os.path.abspath(__file__))
R = random.Random(82)
MOVES = {0x00: 'move', 0x01: 'int', 0x03: 'intrz', 0x04: 'sqrt', 0x18: 'abs', 0x1A: 'neg', 0x20: 'div', 0x22: 'add', 0x23: 'mul', 0x28: 'sub', 0x38: 'cmp', 0x3A: 'tst'}
SIZE = [4, 4, 12, 0, 2, 8, 1, 0]


def rnd(v, bits):                       # to nearest, even
    if not v: return v
    e = 0
    a = abs(v)
    while a >= 2 ** bits: a /= 2; e += 1
    while a < 2 ** (bits - 1): a *= 2; e -= 1
    n = a.numerator // a.denominator
    r = a - n
    n += r > F(1, 2) or (r == F(1, 2) and n & 1)
    return (-1 if v < 0 else 1) * n * F(2) ** e


def sqrt(v, bits):
    e = 200
    while v * F(4) ** e < 4 ** 80: e += 50
    n = math.isqrt(int(v * F(4) ** e))
    return rnd((F(n) + (F(1, 4) if F(n * n) != v * F(4) ** e else 0)) / F(2) ** e, bits)


def ext(v):                             # as three long words
    if not v: return [0, 0, 0]
    e, a = 16383 + 63, abs(v)
    while a >= 2 ** 64: a /= 2; e += 1
    while a < 2 ** 63: a *= 2; e -= 1
    assert a.denominator == 1 and 0 < e < 0x7FFF
    return [(v < 0) << 31 | e << 16, int(a) >> 32, int(a) & 0xFFFFFFFF]


def fl(v, bits, ebits, top):            # single, double: an ordinary number, or a denormal
    if not v: return 0
    s, a, bias = v < 0, abs(v), 2 ** (ebits - 1) - 1
    e = bias + bits - 1
    while a >= 2 ** bits: a /= 2; e += 1
    while a < 2 ** (bits - 1) and e > 1: a *= 2; e -= 1
    assert a.denominator == 1 and e < 2 ** ebits - 1
    a = int(a)
    return s << top | (e if a >> (bits - 1) else 0) << (bits - 1) | a & (2 ** (bits - 1) - 1)


def words(v, fmt):
    if fmt in (0, 4, 6):
        assert v.denominator == 1
        v = int(v)
        return [v >> 16 & 0xFFFF, v & 0xFFFF] if fmt == 0 else [v & 0xFFFF]
    w = [fl(v, 24, 8, 31)] if fmt == 1 else ext(v) if fmt == 2 else [fl(v, 53, 11, 63) >> 32, fl(v, 53, 11, 63) & 0xFFFFFFFF]
    return [h for x in w for h in (x >> 16, x & 0xFFFF)]


class Model:
    """registers, condition codes; run(words, operand) gives the value stored or None"""
    def __init__(self, v): self.r, self.cc = list(v), 0

    def run(self, w, src=None):
        aa = bb = c = 0
        if w[0] >> 12 == 7:
            p, w = w[0], w[1:]
            assert p & 0xF1C0 == 0x7100
            aa, bb, c = p >> 2 & 3, p & 3, (p >> 4 & 3) << 3 | p >> 9 & 7
        x = w[1]
        cls, fmt, lo = x >> 13, x >> 10 & 7, x >> 7 & 7
        if cls == 3:
            v = self.r[aa * 8 + lo]
            if fmt in (0, 4, 6):
                n = int(v) if x & 0x7F == 1 else int(rnd_int(v))
                assert abs(n) < 2 ** (8 * SIZE[fmt] - 1)
                return F(n)
            return rnd(v, 24) if fmt == 1 else rnd(v, 53)
        a = self.r[aa * 8 + fmt] if cls == 0 else src
        b, d = self.r[bb * 8 + lo], (bb * 8 + lo) ^ c
        o = x & 0x7F
        bits = 53 if o < 0x40 or o & 4 else 24
        o = {0x41: 4, 0x45: 4}.get(o, o & ~0x44 if o & 0x40 else o)
        k = MOVES[o]
        r = {'move': lambda: rnd(a, bits), 'int': lambda: rnd_int(a), 'intrz': lambda: F(int(a)), 'sqrt': lambda: sqrt(a, bits), 'abs': lambda: rnd(abs(a), bits),
             'neg': lambda: rnd(-a, bits), 'div': lambda: rnd(b / a, bits), 'add': lambda: rnd(a + b, bits), 'mul': lambda: rnd(a * b, bits), 'sub': lambda: rnd(b - a, bits),
             'cmp': lambda: b - a, 'tst': lambda: a}[k]()
        self.cc = 8 * (r < 0) + 4 * (r == 0)
        if k not in ('cmp', 'tst'): self.r[d] = r


def rnd_int(v):
    n = math.floor(v)
    r = v - n
    return F(n + (r > F(1, 2) or (r == F(1, 2) and n & 1)))


def start():                            # 32 values, no two alike
    v = [F(2 * n + 3) * (-1 if n % 5 == 3 else 1) / (1, 1, 4, 1, 8)[n % 5] for n in range(32)]
    R.shuffle(v)
    return v


def reg(op, s, d, r=None):              # FPs op FPd to FPr
    c = 0 if r is None else r ^ d
    return [0x7100 | (c & 7) << 9 | (c >> 3) << 4 | (s >> 3) << 2 | d >> 3, 0xF200, (s & 7) << 10 | (d & 7) << 7 | op]


def mem(op, fmt, ea, d, r=None, more=()):
    c = 0 if r is None else r ^ d
    return [0x7100 | (c & 7) << 9 | (c >> 3) << 4 | d >> 3, 0xF200 | ea, 0x4000 | fmt << 10 | (d & 7) << 7 | op, *more]


def store(fmt, s, ea, k=0, more=()): return [0x7100 | (s >> 3) << 2, 0xF200 | ea, 0x6000 | fmt << 10 | (s & 7) << 7 | k, *more]


def plain(w): return w[1:] if w[0] == 0x7100 else w      # without a prefix that says nothing, sometimes


# What maggie.library 5.0 has: one of each form, as its words are (T082, read from the released binary)
LIB = '''710c f200 1022|710e f200 0322|710a f200 0222|710f f200 05b8|7106 f200 1ea0|7106 f200 0683|7105 f200 0003|7104 f200 1100|7109 f200 0a80
710f f200 0e00|7101 f200 0023|7108 f200 0023|7105 f200 1e23|710f f200 009a|7103 f200 0ae2|710f f200 00e0|7103 f200 01e3|7103 f200 0928|710c f200 143a
7102 f23c 46a2 *|7102 f228 4722 0018|7102 f229 4280 001c|7102 f211 4780|7101 f21a 4400|7103 f23c 4700 *|7103 f229 4500 0004|7101 f232 4400 2004
7101 f23c 5200 *|7102 f204 43a3|7102 f23c 4623 *|7103 f23c 51e2 *|7103 f23c 46e3 *|7101 f229 4228 001c|7103 f210 4628|7102 f23c 4528 *|7101 f232 4428 2000
7108 f201 6201|7104 f203 6000|7104 f228 6280 0020|710c f210 6580|710c f228 6600 0004'''.replace('\n', '|').split('|')
LIB3 = '''792b f200 18a0|7f05 f200 0e20|7d01 f200 0423|7b06 f200 0aa3|7f1a f200 07a3|7707 f200 0063|7d06 f200 1528|7505 f200 00a8|7d01 f203 4222|7701 f204 4220
7132 f206 43a3|7532 f229 4328 001c|7f31 f211 4428|7512 f229 4528 000c'''.replace('\n', '|').split('|')


class Prog:
    def __init__(self, three):
        self.three, self.code, self.tabs, self.data, self.n = three, [], [], [], 0

    def emit(self, s): self.code.append('\t' + s)
    def dc(self, w): self.emit('dc.w\t' + ','.join('$%04X' % x if isinstance(x, int) else x for x in w))

    def block(self, body, regs=None):
        self.n += 1
        self.m = Model(regs or start())
        self.stores, self.taken = [], 0
        t = len(self.tabs)
        self.tabs.append(None)
        self.emit('move.w\t#%d,d7' % self.n)
        self.emit('lea\t(tab%d).l,a4' % t)
        self.emit('jsr\tload')
        first = list(self.m.r)
        body()
        self.emit('jsr\tcheck')
        longs = [x for v in first for x in ext(v)] + [self.taken] + [x for v in self.m.r for x in ext(v)] + [len(self.stores)] + self.stores
        self.tabs[t] = longs

    def cc(self):                       # the condition codes of the last operation
        self.emit('fmove.l\tfpsr,d0')
        self.emit('and.l\t#$0F000000,d0')
        self.emit('cmp.l\t#$%08X,d0' % (self.m.cc << 24))
        self.emit('bne.l\tbad')

    def branch(self):                   # taken or not: counted in A5
        c, f = R.choice([(0x01, lambda n, z: z), (0x12, lambda n, z: not z and not n), (0x13, lambda n, z: not n), (0x14, lambda n, z: n and not z), (0x1D, lambda n, z: n or z), (0x0E, lambda n, z: not z)])
        self.code.append('\tdc.w\t$F2%02X,4' % (0x80 | c))
        self.emit('addq.l\t#1,a5')
        self.taken += not f(self.m.cc >> 3 & 1, self.m.cc >> 2 & 1)

    def op(self, w, v=None):
        """an instruction; its operand v if it is not a register"""
        w = [int(x, 16) if x != '*' else x for x in w.split()] if isinstance(w, str) else list(w)
        k = 1 if w[0] >> 12 == 7 else 0
        ea, x = w[k] & 0x3F, w[k + 1]
        m, y, cls, fmt = ea >> 3, ea & 7, x >> 13, x >> 10 & 7
        if cls == 0:
            self.dc(w)
            self.m.run(w)
            return
        out = cls == 3
        if out: v = self.m.run(w)
        if v is None: v = F(R.randint(1, 60)) * (1 if fmt in (0, 4, 6) else F(1, 4))
        q = words(v, fmt)
        n = SIZE[fmt]
        if not out: self.m.run([z for z in w if z != '*'], v)
        if m == 7 and y == 4: self.dc([z for z in w if z != '*'] + q); return
        if m == 0:
            if not out: self.emit('move.l\t#$%08X,d%d' % (q[0] << 16 | (q[1] if len(q) > 1 else 0x5A5A) if n == 4 else 0x5A5A0000 | q[0], y))
            else: self.emit('moveq\t#-1,d%d' % y)
            self.dc(w)
            if out:
                z = q[0] << 16 | q[1] if n == 4 else 0xFFFF0000 | q[0] if n == 2 else 0xFFFFFF00 | q[0] & 255
                self.emit('cmp.l\t#$%08X,d%d' % (z, y))
                self.emit('bne.l\tbad')
            return
        # memory: a place of its own, a1 or what the instruction names
        if out:
            at = 'res+%d' % (4 * len(self.stores))
            self.stores += [(q[i] << 16) | q[i + 1] for i in range(0, len(q), 2)] if n >= 4 else [(q[0] & 255) << 24 | 0x5A5A5A if n == 1 else q[0] << 16 | 0x5A5A]
        else:
            at = 'op%d' % len(self.data)
            self.data.append(q if n > 1 else [(q[0] & 255) << 8])
        disp = 0
        if m == 5: disp = w[k + 2]
        if m == 6:
            disp = w[k + 2] & 0xFF
            self.emit('moveq\t#0,d%d' % (w[k + 2] >> 12 & 7))
        if m == 4: disp = -n
        if m == 7 and y == 2: self.dc(w[:k + 2] + [at + '-*']); return
        if m == 7: self.dc(w[:k + 2] + ['(%s)>>16' % at, '(%s)&$FFFF' % at]); return
        self.emit('lea\t(%s-%d).l,a%d' % (at, disp, y) if disp >= 0 else 'lea\t(%s+%d).l,a%d' % (at, -disp, y))
        self.dc(w)
        if m in (3, 4):
            self.emit('cmp.l\t#%s+%d,a%d' % (at, n if m == 3 else 0, y))
            self.emit('bne.l\tbad')

    def pick(self, lo): return R.randrange(8) if lo else R.randrange(8, 32)

    def places(self):
        """every operation with low and high registers in every place"""
        ops = [0x00, 0x01, 0x03, 0x04, 0x18, 0x1A, 0x20, 0x22, 0x23, 0x28, 0x38, 0x3A, 0x40, 0x41, 0x44, 0x45, 0x58, 0x5A, 0x60, 0x62, 0x63, 0x64, 0x66, 0x67, 0x68, 0x6C]
        ops = [o for o in ops if not (self.three and o in (0x38, 0x3A))]
        def one(todo):
            for o, s, d, r in todo:
                if o in (0x04, 0x41, 0x45): self.op(reg(0x18, s, s))
                self.op(reg(o, s, d, r))
                self.cc()
        todo = []
        for o in ops:
            for lo in range(4):
                while True:
                    s, d = self.pick(lo & 1), self.pick(lo & 2)
                    if s != d: break
                if not self.three: todo.append((o, s, d, None)); continue
                for r in (s, self.pick(1), self.pick(0)):
                    if r != d: todo.append((o, s, d, r))
        R.shuffle(todo)
        for i in range(0, len(todo), 12): self.block(lambda: one(todo[i:i + 12]))

    def forms(self):
        """formats and addressing modes; what the library has"""
        def ld(fmts, eas):
            for f in fmts:
                for ea, more in eas:
                    d = self.pick(R.random() < .3)
                    self.op(mem(R.choice([0x00, 0x22, 0x28, 0x23, 0x20, 0x62]), f, ea, d, R.randrange(32) if self.three else None, more))
        eas = [(0x10, ()), (0x19, ()), (0x21, ()), (0x2A, (0x1234,)), (0x2B, (0x60,)), (0x32, (0x3808,)), (0x33, (0x4C10,)), (0x3A, (0,)), (0x39, (0, 0)), (0x3C, ())]
        for f in (0, 1, 2, 4, 5, 6): self.block(lambda: ld([f], eas + [(0x05, ())] * (f in (0, 1, 4, 6))))
        if not self.three:
            def st(f):
                for ea, more in eas[:7] + eas[8:9] + [(0x03, ())] * (f in (0, 1, 4, 6)):
                    s = self.pick(R.random() < .3)
                    if f in (0, 4, 6): self.op(mem(0, 5, 0x3C, s), F(R.randint(-400, 400), 4))
                    self.op(store(f, s, ea, R.choice([0, 1]) if f in (0, 4, 6) else 0, more))
            for f in (0, 1, 2, 4, 5, 6): self.block(lambda: st(f))
            def tiny():                  # numbers that make a 68040 trap
                for f, v in ((1, F(1, 2 ** 149)), (1, F(-0x7FFFFF, 2 ** 149)), (5, F(3, 2 ** 1074)), (5, F(2 ** 52 - 1, 2 ** 1074))):
                    for o in (0x00, 0x22, 0x23, 0x20, 0x1A, 0x28):
                        self.op(mem(o, f, 0x3C, self.pick(0)), v)
                        self.cc()
                    self.op(mem(0x38, f, 0x11, self.pick(0)), v)
                    self.cc()
                    self.op(mem(0x3A, f, 0x11, 9), v)
                    self.cc()
            self.block(tiny)
        for i in range(0, len(self.lib()), 8): self.block(lambda: [self.op(x) for x in self.lib()[i:i + 8]])

    def lib(self): return LIB3 if self.three else LIB

    def chain(self):
        """each instruction needs what the last ones wrote; registers whose numbers have the same low bits; a value that is not ordinary now and then"""
        a = R.randrange(8)
        some = [a, a + 8, a + 16, a + 24, R.randrange(32), R.randrange(32)]
        last = some[0]
        for _ in range(R.randint(12, 26)):
            big = max(abs(v) for v in self.m.r)
            small = min(abs(v) for v in self.m.r if v)
            s, d, r = R.choice(some), R.choice(some), R.choice(some)
            if R.random() < .5: s = last
            elif R.random() < .5: d = last
            o = R.choice([0x22, 0x22, 0x28, 0x28, 0x23, 0x00, 0x1A, 0x62, 0x63, 0x20, 0x03, 0x18])
            if big > F(2) ** 300 or small < F(1, 2 ** 300) or (o == 0x20 and not self.m.r[s]) or (o in (1, 3) and big > 2 ** 60): o = 0x00; s = R.choice(some)
            c = R.random()
            if c < .62: w = reg(o, s, d, r if self.three and R.random() < .7 else None)
            elif c < .74:
                f = R.choice([0, 1, 4, 5])
                w = mem(o, f, R.choice([0x3C, 0x11, 0x02 if f != 5 else 0x3C]), d, r if self.three and R.random() < .7 else None)
            elif c < .84:
                w = reg(0x38, s, d) if R.random() < .7 else reg(0x3A, s, 0)
                self.op(w)
                self.branch()
                continue
            elif c < .95:
                if len(self.stores) < 60: self.op(store(R.choice([1, 2, 5]) if F(1, 2 ** 100) < abs(self.m.r[s]) < 2 ** 100 else 2, s, 0x11))
                continue
            else:                        # not ordinary for the pipeline
                w = mem(0x23, 2, 0x3C, d)
                self.op(w, F(2) ** R.choice([90, -90]))
                last = d
                continue
            t = Model(self.m.r)         # (the model has one zero: no operation that could give the other)
            t.run(w, F(1))
            if t.cc & 4 and o not in (0x00, 0x18, 0x22, 0x28): w[2] = w[2] & ~0x7F | 0x18
            if o & 0x40 and any(v and not F(1, 2 ** 120) < abs(v) < 2 ** 120 for v in t.r): w[2] &= ~0x40     # (nor the range of a single)
            self.op(plain(w) if R.random() < .5 else w)
            last = (((w[0] & 3) * 8 + (w[2] >> 7 & 7)) ^ (w[0] >> 9 & 7 | (w[0] >> 4 & 3) << 3))
        if R.random() < .5: self.cc()

    def text(self):
        self.places()
        self.forms()
        for _ in range(45 if self.three else 60): self.block(self.chain)
        s = open(os.path.join(HERE, 't_fpbank.in')).read()
        o = ['; Written by tb/tools/gen_fpbank.py from tb/tools/t_fpbank.in', 'THREE\tequ\t%d' % self.three, s.replace('@CODE@', '\n'.join(self.code))]
        o += ['\torg\t$40000', 'tables:']
        at = 0x40000
        for i, t in enumerate(self.tabs):
            if (at & 0xF000) + 4 * len(t) + (at & 0xFFF) > 0xEF00: at = (at & ~0xFFFF) + 0x10000; o.append('\torg\t$%X' % at)
            o.append('tab%d:' % i)
            o += ['\tdc.l\t' + ','.join('$%X' % x for x in t[j:j + 12]) for j in range(0, len(t), 12)]
            at += 4 * len(t)
        return '\n'.join(o) + '\n'

    def operands(self): return '\n'.join('op%d:\tdc.w\t%s\n\tcnop\t0,4' % (i, ','.join('$%04X' % x for x in d)) for i, d in enumerate(self.data))


for three in (0, 1):
    p = Prog(three)
    t = p.text().replace('@DATA@', p.operands())
    open(os.path.join(HERE, '../asm/t_fpbank%s.s' % ('3' if three else '')), 'w').write(t)
    print('t_fpbank%s: %d blocks' % ('3' if three else '', p.n))

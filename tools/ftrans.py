#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""T072: the microprograms, constants and tables of FSIN, FCOS, FSINCOS and FTAN (rtl/ap68080_ftrans.sv).

  tools/ftrans.py           writes rtl/gen/ap68080_ftrans_{prog,rom}.svh and ref/ftrans_rom.h
  tools/ftrans.py check     the same, but only compares with the files that are there
  tools/ftrans.py list      the programs, readable

The method (doc/ARCHITECTURE.md section 9); every step is one operation of the FPU, rounded to nearest in 53 bits:
  1. x = xh + xl (24 + 29 bits).  Times 1/(2 pi), cut into chunks of 24 bits: these products are exact.  A row of 7 chunks
     for every 16 exponents starts where a product is no whole number of turns any more (Payne and Hanek).
  2. The sum without its whole turns = n/512 + f, n = 0 .. 511, |f| <= 1/1024; r = 2 pi f as A + B, A exact.
  3. sin or cos of n/512 turns from the table (128 angles, each value as 24 + 53 bits), of r from two terms each.
  4. The result as a sum hi + lo, |lo| < 2^-13 |hi|, which the state machine adds with FPCR's mode and precision (FTAN: divides).
"""
import os, random, sys
import mpmath as mm

mm.mp.prec = 1400
TEMPS = range(8, 32)              # the registers behind FP0 to FP7
TX = 8                            # x is put there before the first word
FIRST = -3                        # ... as if in this slot
TAIL = 0xF0                       # the second result of FSINCOS
MV, ADD, MUL = 0, 1, 2


# --------------------------------------------------------------------------------------------------------- constants
def rnd(v, bits):
    """v rounded to nearest, as mpf"""
    if v == 0:
        return mm.mpf(0)
    e = mm.frexp(v)[1]
    return mm.ldexp(mm.nint(mm.ldexp(v, bits - e)), e - bits)


def split(v):
    hi = rnd(v, 24)
    return hi, rnd(v - hi, 53)


def word(v):
    """the register's 69 bits: sign, exponent, mantissa"""
    v = mm.mpf(v)
    if v == 0:
        return 0
    m, e = mm.frexp(abs(v))
    m = mm.ldexp(m, 53)
    assert m == int(m)
    return int(v < 0) << 68 | (e - 1 + 16383) << 53 | int(m)


def lin(f, lim):
    """f(z) = c + d z on 0..lim, for an error that counts z times: nodes of the third Chebyshev polynomial, one zero at 0"""
    c = mm.cos(mm.pi / 6)
    a, b = c / (1 + c) * lim, 2 * c / (1 + c) * lim
    d = (f(b) - f(a)) / (b - a)
    return rnd(f(a) - d * a, 53), rnd(d, 53)


R2 = (mm.pi / 512 * mm.mpf('1.0001')) ** 2
CONST = {'m50': mm.mpf(1.5) * 2 ** 2, 'm9': mm.mpf(1.5) * 2 ** 43}
CONST['p1'], CONST['p2'] = split(2 * mm.pi)
CONST['p'] = rnd(2 * mm.pi, 53)
CONST['s3'], CONST['s5'] = lin(lambda z: (mm.sin(mm.sqrt(z)) / mm.sqrt(z) - 1) / z, R2)
CONST['c2'], CONST['c4'] = lin(lambda z: (mm.cos(mm.sqrt(z)) - 1) / z, R2)


def rom():
    """0 to 511: rows of chunks, 8 words each, the last one of row k is constant k; 512 up: {angle, cosine, low part}"""
    w = [0] * 1024
    for k in range(64):
        for j in range(7):
            low = 50 - 16 * k - 24 * j - 23                 # weight of the chunk's last bit
            w[8 * k + j] = word(mm.ldexp(int(mm.floor(mm.ldexp(1 / (2 * mm.pi), -low))) & 0xFFFFFF, low))
    for k, v in enumerate(CONST.values()):
        w[8 * k + 7] = word(v)
    for i in range(128):
        for c, f in enumerate((mm.sin, mm.cos)):
            w[512 + 4 * i + 2 * c], w[513 + 4 * i + 2 * c] = map(word, split(f(mm.pi * i / 256)))
    return w


# --------------------------------------------------------------------------------------------------------- programs
class Op:
    def __init__(s, k, a=None, b=None, neg=0, sgl=0, fi=0, ca=None):
        s.k, s.a, s.b, s.neg, s.sgl, s.fi, s.ca = k, a, b, neg, sgl, fi, ca
        s.need = []                                         # a table's word: the operation whose result has the index


class Prog:
    def __init__(s, both, big):
        s.ops = []
        x = Op('x')
        c = [s.con(16 + j) if big or j > 1 else None for j in range(7)]
        k = {n: s.con(i) for i, n in enumerate(CONST)}
        xh = s.op(MV, x, sgl=1)
        xl = s.sub(x, xh)
        h = [s.mul(xh, c[j]) if j and c[j] else None for j in range(7)]
        lo = [s.mul(xl, c[j]) if c[j] else None for j in range(6)]
        if big:                                             # below: h[1], l[0] and l[1] are 0
            t = s.add(s.frac(h[1]), lo[0])
            t = s.add(s.frac(t), h[2])
            t = s.frac(s.add(s.frac(t), lo[1]))
        else:
            t = s.frac(h[2])
        ph = s.sub(s.add(h[3], k['m50']), k['m50'])         # the upper parts, multiples of 2^-50
        pl = s.sub(s.add(lo[2], k['m50']), k['m50'])
        low = s.add(s.add(s.sub(h[3], ph), s.sub(lo[2], pl)),
                    s.add(s.add(h[4], lo[3]), s.add(s.add(h[5], lo[4]), s.add(h[6], lo[5]))))
        s.n = s.add(s.add(t, s.add(h[3], lo[2])), k['m9'])  # its last 9 bits are n
        t = s.sub(s.add(t, s.add(ph, pl)), s.sub(s.n, k['m9']))                     # exact
        fh = s.add(t, low)
        fl = s.sub(low, s.sub(fh, t))
        f1 = s.op(MV, fh, sgl=1)
        a = s.mul(f1, k['p1'])
        r1 = s.op(MV, a, sgl=1)                             # r = r1 + r2 + r3 (24 bits, the rest of A, B)
        r2 = s.add(s.sub(a, r1), s.mul(s.sub(fh, f1), k['p1']))
        r3 = s.add(s.mul(fh, k['p2']), s.mul(fl, k['p']))
        r = s.mul(fh, k['p'])                               # r, rounded: enough for the terms behind the first
        z = s.mul(r, r)
        q = s.mul(s.mul(r, z), s.add(k['s3'], s.mul(k['s5'], z)))
        sb = s.add(r2, s.add(r3, q))                                                # sin r = r1 + sb
        w = s.mul(z, s.add(k['c2'], s.mul(k['c4'], z)))                             # cos r - 1

        def result(o):
            """u + (v sin r + u (cos r - 1)): u and v are the sine and cosine of n, or the cosine and minus the sine"""
            u1, u2, v1, v2 = (s.con(24 + 2 * i + o, s.n) for i in range(4))
            m = s.mul(v1, r1)                                                       # exact
            hi = s.add(u1, m)
            e = s.sub(m, s.sub(hi, u1))
            return hi, s.add(s.add(s.add(e, u2), s.add(s.mul(v2, r1), s.mul(s.add(u1, u2), w))), s.mul(s.add(v1, v2), sb))
        if both:
            c, n = result(1), result(0)
            s.fins = [('cos', c), ('tan', (s.add(*c), s.add(*n))), ('sin', n)]
        else:
            s.fins = [('', result(0))]
        s.x = x

    def op(s, k, a, b=None, **o):
        s.ops.append(Op(k, a, b, **o))
        return s.ops[-1]

    def con(s, ca, need=None):
        s.ops.append(Op('c', ca=ca))
        s.ops[-1].need = [need] if need else []
        return s.ops[-1]

    def add(s, a, b):
        return s.op(ADD, a, b)

    def sub(s, b, a):                                       # b - a
        return s.op(ADD, a, b, neg=1)

    def mul(s, a, b):
        return s.op(MUL, a, b)

    def frac(s, a):
        return s.sub(a, s.op(MV, a, fi=1))

    # an operation in slot t: another one can use it from t + 5 on (then forwarded into P1), the state machine from t + 6 on;
    # it is written in t + 6.  A word of the ROM asked for in t is written in t + 2 and there from t + 3 on.  One write a slot.
    # The index: taken 6 slots behind the operation that gives it, used from the next slot on.
    @staticmethod
    def after(d):
        return 3 if d.k == 'c' else 5

    def schedule(s, noise, rng):
        use = {}
        for o in s.ops:
            for d in (o.a, o.b):
                if d:
                    use.setdefault(d, []).append((o, s.after(d)))
            for d in o.need:
                use.setdefault(d, []).append((o, 7))
        height = {}
        for o in reversed(s.ops):
            height[o] = max([6] + [height[u] + n for u, n in use.get(o, [])])
        key = {o: height[o] + (rng.uniform(0, noise) if noise else 0) for o in s.ops}
        at, wr, todo, t = {s.x: FIRST}, {FIRST + 6}, list(s.ops), 0
        while todo:
            def ready(o):
                return all(d in at and t >= at[d] + s.after(d) for d in (o.a, o.b) if d) and all(d in at and t >= at[d] + 7 for d in o.need)
            for const in (True, False):
                late = t + (2 if const else 6)
                can = [o for o in todo if (o.k == 'c') == const and ready(o)] if late not in wr else []
                # a constant only when it is needed soon
                if const:
                    can = [o for o in can if key[o] >= max(key[p] for p in todo) - 14]
                if can:
                    o = max(can, key=key.get)
                    at[o] = t
                    wr.add(late)
                    todo.remove(o)
            t += 1
        fin, t = [], max(at.values()) + 3
        for name, v in s.fins:
            t = max([t] + [at[d] + (6 if d.k != 'c' else 3) for d in v])
            fin.append((name, v, t if name != 'sin' else TAIL))
            t += 4                                          # nothing in the three words behind it: the counter stands there then
        return at, fin

    def registers(s, at, fin):
        last = {}
        for o in s.ops:
            for d in (o.a, o.b):
                if d:
                    last[d] = max(last.get(d, -9), at[o])
        for _, v, t in fin:
            for d in v:
                last[d] = max(last.get(d, -9), t)
        free = {r: -99 for r in TEMPS}                      # the first slot in which a new value may begin
        reg = {}
        for o in sorted([s.x] + s.ops, key=lambda o: at[o] + (2 if o.k == 'c' else 0)):
            begin = at[o] + (2 if o.k == 'c' else 0)
            can = [r for r in TEMPS if free[r] <= begin] if o is not s.x else [TX]
            if not can:
                return None
            reg[o] = min(can, key=lambda r: (-free[r], r))
            free[reg[o]] = max(last[o] + 1, at[o] + 7)
        return reg

    def words(s):
        rng = random.Random(72)
        best = None
        for i in range(400):
            at, fin = s.schedule((i % 20) * .7, rng)
            end = max(t for n, _, t in fin if n != 'sin')
            if best and end >= best[0]:
                continue
            reg = s.registers(at, fin)
            if reg:
                best = end, at, fin, reg
        end, at, fin, reg = best
        assert end + 3 < TAIL
        w = [0] * 256
        for o in s.ops:
            t = at[o]
            if o.k == 'c':
                w[t] |= o.ca << 23
                w[t + 2] |= reg[o] << 28 | 1 << 33
                continue
            b = o.b or o.a
            w[t] |= 1 | o.k << 1 | o.neg << 3 | o.sgl << 4 | o.fi << 5 | (at[o.a] + 5 == t and o.a.k != 'c') << 6 | (at[b] + 5 == t and b.k != 'c') << 7
            w[t] |= reg[o.a] << 8 | reg[b] << 13 | reg[o] << 18
            if o is s.n:
                w[t + 6] |= 1 << 34
        for name, (b, a), t in fin:                         # hi + lo; the cosine divides
            if name == 'tan':
                a, b = b, a
            assert not w[t] | w[t + 1] | w[t + 2] | w[t + 3]
            w[t] = ADD << 1 | reg[a] << 8 | reg[b] << 13 | (name == 'tan') << 18 | 1 << 35
        return w, end, len(set(reg.values()))


def programs():
    out = []
    for both in (0, 1):
        for big in (0, 1):
            w, end, n = Prog(both, big).words()
            print('%s, |x| %s 2^17: result in slot %d, %d registers' % (('FSIN, FCOS', 'FSINCOS, FTAN')[both], ('<', '>=')[big], end, n), file=sys.stderr)
            out += w
    return out


def main():
    os.chdir(os.path.dirname(os.path.abspath(__file__)) + '/..')
    p, r = programs(), rom()
    if sys.argv[1:] == ['list']:
        for i, w in enumerate(p):
            if w:
                f = lambda b, n: w >> b & (1 << n) - 1
                print('%d.%03d' % (i >> 8, i & 255), 'T%-2d = T%-2d %s T%-2d%s%s%s%s' % (f(18, 5), f(13, 5), ('mv', '-+'[not f(3, 1)], '*')[f(1, 2)], f(8, 5),
                      ' single' * f(4, 1), ' int' * f(5, 1), ' fa' * f(6, 1), ' fb' * f(7, 1)) if w & 1 else ' ' * 16,
                      '| rom %d' % f(23, 5) if f(23, 5) else '', '| T%d from rom' % f(28, 5) if f(33, 1) else '', '| index' * f(34, 1), '| END T%d T%d %d' % (f(13, 5), f(8, 5), f(18, 1)) if f(35, 1) else '')
        return
    note = '// Written by tools/ftrans.py: do not edit\n'
    files = {'rtl/gen/ap68080_ftrans_prog.svh': note + ''.join("prog[%d] = 36'h%x;\n" % (i, v) for i, v in enumerate(p)),
             'rtl/gen/ap68080_ftrans_rom.svh': note + ''.join("crom[%d] = 69'h%x;\n" % (i, v) for i, v in enumerate(r)),
             'ref/ftrans_rom.h': note + 'static const u64 ftrans_prog[1024] = {\n' + ''.join('0x%xull,%s' % (v, ' \n'[i % 8 == 7]) for i, v in enumerate(p)) +
             '};\nstatic const FpReg ftrans_rom[1024] = {\n' + ''.join('{0x%x, 0x%xull},%s' % (v >> 53, (v & (1 << 53) - 1) << 11, ' \n'[i % 4 == 3]) for i, v in enumerate(r)) + '};\n'}
    for name, text in files.items():
        if sys.argv[1:] == ['check']:
            if open(name).read() != text:
                raise SystemExit('FTRANS FAIL: %s is not what tools/ftrans.py makes' % name)
        else:
            open(name, 'w').write(text)
    if sys.argv[1:] == ['check']:
        print('FTRANS PASS')


main()

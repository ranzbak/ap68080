#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The table of tb/asm/t_fpint.s: FMOVE.L, .W and .B of an FP register, by exact fractions (T080).

tb/tools/gen_fpint.py > tb/asm/t_fpint.i

A row: the operand (extended, 53 bits), then for each rounding mode the long word, the word, the byte and a zero, and for
each of the three the exception byte of FPSR and the accrued one, two bytes 0.
"""
import random
from fractions import Fraction as F

random.seed(80)
FMT = (32, 16, 8)


def rnd(v, mode):                    # nearest, zero, minus, plus
    f = v.numerator // v.denominator
    r = v - f
    if mode == 1:
        return f + (v < 0 and r != 0)
    if mode == 2:
        return f
    if mode == 3:
        return f + (r != 0)
    return f + (r > F(1, 2) or (r == F(1, 2) and f & 1))


def store(s, e, m, bits, mode):      # result, exception byte, accrued byte
    if e == 0x7FFF and m & (1 << 63) - 1:
        snan = not m >> 62 & 1
        return (m | 1 << 62) >> 64 - bits, 0x40 if snan else 0x20, 0x80
    lo, hi = -(1 << bits - 1), (1 << bits - 1) - 1
    if e == 0x7FFF:
        return (lo if s else hi) & (1 << bits) - 1, 0x20, 0x80
    v = F(m) * F(2) ** (e - 16383 - 63) * (-1 if s else 1)
    r = rnd(v, mode)
    if not lo <= r <= hi:
        return (lo if s else hi) & (1 << bits) - 1, 0x20, 0x80
    x = r != v
    return r & (1 << bits) - 1, 2 * x, 8 * x


def ext(v):                          # a fraction with at most 53 bits
    if v == 0:
        return 0, 0, 0
    s, v = v < 0, abs(v)
    e = v.numerator.bit_length() - v.denominator.bit_length()
    while F(2) ** e > v:
        e -= 1
    while F(2) ** (e + 1) <= v:
        e += 1
    m = v / F(2) ** e * (1 << 63)
    if m.denominator != 1 or int(m) & 0x7FF:
        return None                  # needs more than 53 bits
    return int(s), e + 16383, int(m)


rows = []
for n in (7, 15, 31, 32):            # the last that fits, and the first that does not, whatever the mode
    u = F(2) ** (n - 53)
    for base in (F(2) ** n, F(2) ** n - 1, F(2) ** n + 1):
        for d in (0, F(1, 2), F(-1, 2), F(1, 2) - u, F(-1, 2) + u, u * 2, -u, F(1, 4)):
            for s in (1, -1):
                rows.append(ext(s * (base + d)))
for v in (0, 1, 2, 3, F(1, 2), F(3, 2), F(5, 2), F(7, 2), F(1, 2) + F(1, 1 << 53), F(1, 2) - F(1, 1 << 54), F(1, 4), F(3, 4), F(255, 2), F(511, 4)):
    rows += [ext(F(v)), ext(-F(v))]
rows.append((1, 0, 0))
for e in (-1, -2, -52, -53, -54, -55, -56, -57, -59, -60, -61, -62, -63, -64, -65, -100, -16000, 33, 34, 40, 51, 52, 53, 59, 60, 61, 62, 63, 64, 65, 116, 117, 200, 16383):
    for m in (1 << 63, (1 << 64) - 0x800, 1 << 63 | random.getrandbits(52) << 11):
        rows.append((random.getrandbits(1), e + 16383, m))
for m in (0, 1 << 63):               # infinities, NaNs
    rows += [(0, 0x7FFF, m), (1, 0x7FFF, m)]
for m in (0xFFFFFFFFFFFFF800, 0xC000000000000000, 0x8123456789ABC800, 0x92345678FEDCB800):
    rows += [(0, 0x7FFF, m), (1, 0x7FFF, m)]
for _ in range(80):
    e = random.randrange(-3, 34)
    m = 1 << 63 | random.getrandbits(52) << 11
    k = random.randrange(4)
    if k and 0 <= e < 50:            # few bits behind the point
        m &= -1 << 63 - e - k
    rows.append((random.getrandbits(1), e + 16383, m))
rows = [r for r in dict.fromkeys(rows) if r]
print('; made by tb/tools/gen_fpint.py - do not edit')
for s, e, m in rows:
    b = [s << 31 | e << 16, m >> 32, m & 0xFFFFFFFF]
    for mode in range(4):
        (l, lx, la), (w, wx, wa), (c, cx, ca) = (store(s, e, m, n, mode) for n in FMT)
        b += [l, w << 16 | c << 8, lx << 24 | la << 16 | wx << 8 | wa, cx << 24 | ca << 16]
    print('\tdc.l\t' + ','.join('$%08X' % x for x in b))

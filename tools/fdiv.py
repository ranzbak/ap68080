#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""T067: the table behind FDIV and FSQRT (rtl/ap68080_fdiv.sv), and the proof that they are correctly rounded.

  tools/fdiv.py           proves the bound, then writes rtl/gen/ap68080_fdiv_rom.svh
  tools/fdiv.py check     the same, but only compares with the file that is there
  tools/fdiv.py model N   the unit's integer arithmetic for N random and N hard operands against exact arithmetic

Method: three digits d of 18 bits (signed, they overlap a little), each an estimate from the remainder R that is then
taken out exactly.  u = 2^-18j is the place of digit j; a, b in [1,2) are the mantissas, x in [1,4) the radicand.
  divide   Q = sum d u;  R = (b - a Q) / u              next R = 2^18 R - d a              d ~ 2^18 R f, f = 1/a
  root     Q = sum d u;  R = (x - Q^2) / u              next R = 2^18 R - d (2 Q + d u)    d ~ 2^18 R f, f = 1/(2 sqrt x)
                                                                                           (the first: d ~ 2^18 2x f)
R is exact, so its sign and whether it is 0 say on which side of Q the true value lies.  What must be proved is only that the
error rho = (true value - Q) / u of the last digit is in [-1, 1): then the 55 bits wanted are Q, or Q - 1 if R < 0.

The estimate, with r the table's value for f, r - f in [E0, E1], and RT = R cut to 21 places:
  d = floor(floor(RT rh 2^18 2^G + C) + floor(RT rl 2^18 2^G)) / 2^G), r = rh + rl its upper 17 and lower 7 bits
  2^18 R f - d is in  -c + [0, 1 + 1/2^G + r/8) - 2^18 R (r - f),  c = C / 2^G
and for the root's second digit rho1^2 f more, since f is taken at sqrt x and not at the first digit."""
import os
import random
import sys
from decimal import Decimal as D, getcontext, ROUND_FLOOR
from math import isqrt

getcontext().prec = 50
K, G = 18, 3                        # bits of a digit; places of the two halves of an estimate below 1
VF, SF, XB, XF, RF = 23, 13, 17, 25, 24   # places of the table's value and slope; bits and places of dx; places of r
# half of the span of the roundings in d's floor, plus that of RT's cut at a middle r: in units of 2^-20 (the estimate's product has 38 places)
C = round((0.5 + 0.5 ** (G + 1) + 0.045) * 2 ** 20)


def f(sq, x):                       # what the table approximates, and its slope's size, at a (divide) or x (root)
    return (1 / (2 * x.sqrt()), 1 / (4 * x * x.sqrt())) if sq else (1 / x, 1 / (x * x))


def cell(i):
    """index -> (root, scale of x to the mantissa, mantissa at dx = 0, first and last dx + 1)"""
    # {sq, m[51:44], sq ? odd exponent : m[43]}; dx = m[43:27] for both, so a divide's entry sees one half of its range
    sq, low, m = i >> 9, i & 1, D(1) + D(i >> 1 & 255) / 256
    return (1, 1 + low, m, 0, 1 << XB) if sq else (0, 1, m, low << XB - 1, (1 + low) << XB - 1)


def errors(i, v, s):
    """the smallest and largest r - f of an entry, over every mantissa of its cell"""
    sq, k, m, x0, x1 = cell(i)
    g = lambda dx: D(v) / 2 ** VF - D(s) / 2 ** SF * dx / 2 ** XF - f(sq, k * (m + D(dx) / 2 ** XF))[0]
    # g is concave in dx (f is convex): smallest at an end, largest where the slopes agree
    slope = D(s) / 2 ** SF
    a = [g(D(x0)), g(D(x1))]
    lo, hi = D(x0), D(x1)
    if f(sq, k * (m + lo / 2 ** XF))[1] * k > slope > f(sq, k * (m + hi / 2 ** XF))[1] * k:
        for _ in range(80):
            c = (lo + hi) / 2
            if f(sq, k * (m + c / 2 ** XF))[1] * k > slope: lo = c
            else: hi = c
        top = g(lo)
    else:
        top = max(a)
    # the mantissa's bits below dx make f smaller by up to slope(x0) / 2^XF; r is cut to RF places
    return min(a) - D(2) ** -RF, top + f(sq, k * (m + D(x0) / 2 ** XF))[1] * k / 2 ** XF + D(10) ** -30


def entry(i):
    sq, k, m, x0, x1 = cell(i)
    a, b = (f(sq, k * (m + D(x) / 2 ** XF))[0] for x in (x0, x1))
    s = int(((a - b) / (D(x1 - x0) / 2 ** XF) * 2 ** SF).to_integral_value())
    v = int((a + D(s) / 2 ** SF * x0 / 2 ** XF) * 2 ** VF)
    while sum(errors(i, v, s)) > 0: v -= 1
    while sum(errors(i, v + 1, s)) < -sum(errors(i, v, s)): v += 1
    return min(v, 2 ** VF - 1), s


def bound(i, v, s):
    """the intervals of rho after each of the three digits"""
    sq, k, m, x0, x1 = cell(i)
    E, out = errors(i, v, s), []
    lo, hi = k * (m + D(x0) / 2 ** XF), k * (m + D(x1) / 2 ** XF)
    c, r = D(C) / 2 ** 20, f(sq, lo)[0] + max(E)
    for j in range(3):
        # the largest |R| in front of the digit, times 2^18: the first is b, or 2x; then rho a, or rho (2 sqrt x - rho u)
        R = (2 * hi if sq else D(2)) if j == 0 else max(abs(out[-1][0]), abs(out[-1][1])) * ((2 * hi.sqrt() + D(2) ** -15) if sq else hi)
        assert R <= 8                   # (8 itself is not reached)
        p = [2 ** K * R * e for e in E]
        neg, pos = (min(-p[0], -p[1]), max(-p[0], -p[1])) if j == 0 else (-max(map(abs, p)), max(map(abs, p)))
        second = max(abs(x) for x in out[-1]) ** 2 * f(sq, lo)[0] * D(2) ** (K - K * j) if sq and j else D(0)
        out.append((-c + neg, -c + 1 + D(2) ** -G + r / 8 + pos + second))
    return out


# ---------------------------------------------------------------------------------- the unit's integers
def estimate(R, r):                 # R with 54 places, r with 24
    rt = R >> 33
    h, l = (rt * (r >> 7) + C) >> 20 - G, (rt * (r & 127)) >> 27 - G
    return (h + l) >> G


def unit(sq, a, b, odd, rom):       # 53-bit mantissas -> (55 bits of the quotient or root, inexact)
    m = a & (1 << 52) - 1
    v, s = rom[sq << 9 | (m >> 44) << 1 | (odd if sq else m >> 43 & 1)]
    r = ((v << 15) - s * (m >> 27 & (1 << XB) - 1)) >> 14
    A = a << 2
    R = (A << odd) if sq else b << 2
    Q = 0                           # twice the quotient or root, 54 places
    for j in range(3):
        d = estimate(2 * R if sq and j == 0 else R, r)
        assert abs(d) < 1 << 20
        sh = 36 - 18 * j
        T = Q + (d << sh) if sq else A
        R = (R << 18) - d * T
        assert -(1 << 57) <= R < 1 << 57 and 0 <= T < 1 << 57
        Q += 2 * (d << sh)
    assert not Q & 1
    return (Q >> 1) - (R < 0), R != 0


def model(n, rom):
    rng = random.Random(67)
    top = 1 << 53
    def man():
        k = rng.randrange(6)
        m = rng.getrandbits(52)
        if k == 0: m = rng.getrandbits(4)
        if k == 1: m = (1 << 52) - 1 - rng.getrandbits(4)
        if k == 2: m &= -1 << rng.randrange(52)
        if k == 3: m |= (1 << rng.randrange(52)) - 1
        return 1 << 52 | m
    def one(sq, a, b, odd):
        q, st = unit(sq, a, b, odd, rom)
        if sq: x = a << 56 + odd; t = isqrt(x); w = (t, t * t != x)
        else: w = ((b << 54) // a, (b << 54) % a != 0)
        assert (q, st) == w, ('root' if sq else 'divide', hex(a), hex(b), odd, hex(q), st, hex(w[0]), w[1])
    for _ in range(n):
        one(0, man(), man(), 0); one(1, man(), 0, rng.randrange(2))
        # quotients and roots exactly at, or next to, a number of up to 55 bits
        q = man() >> rng.randrange(40); a = man() >> rng.randrange(30)
        a <<= 53 - a.bit_length()
        p = q * a; b = p >> max(0, p.bit_length() - 53); b <<= 53 - b.bit_length()
        for e in (-1, 0, 1):
            if top >> 1 <= b + e < top: one(0, a, b + e, 0)
        t = man() * 4 + rng.randrange(4); x = t * t
        for odd in (0, 1):
            y = (x >> 56 + odd)
            for e in (-1, 0, 1):
                if top >> 1 <= y + e < top: one(1, y + e, 0, odd)
    print('MODEL PASS: %d rounds' % n)


def main():
    os.chdir(os.path.dirname(os.path.abspath(__file__)) + '/..')
    rom = [entry(i) for i in range(1024)]
    assert all(0 <= v < 1 << VF and 0 <= s < 1 << SF for v, s in rom)
    worst = [max(max(-p[j][0], p[j][1]) for p in w) for j in range(3) for w in [[bound(i, *rom[i]) for i in rng] for rng in (range(512), range(512, 1024))]]
    print('largest error behind each digit, in its last place: divide %.3f %.3f %.3f, root %.3f %.3f %.3f' % tuple(worst[0::2] + worst[1::2]))
    if max(worst[4:]) >= 1: raise SystemExit('FDIV FAIL: the last digit can be off by more than one')
    if sys.argv[1:2] == ['model']: return model(int(sys.argv[2]), rom)
    name = 'rtl/gen/ap68080_fdiv_rom.svh'
    text = '// Written by tools/fdiv.py: do not edit\n' + ''.join("rom[%d] = 36'h%x;\n" % (i, v << SF | s) for i, (v, s) in enumerate(rom))
    if sys.argv[1:] == ['check']:
        if open(name).read() != text: raise SystemExit('FDIV FAIL: %s is not what tools/fdiv.py makes' % name)
    else: open(name, 'w').write(text)
    print('FDIV PASS')


main()

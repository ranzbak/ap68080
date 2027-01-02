#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The table of rtl/ap68080_div.sv, and the proof that its quotient needs one correction at most.

  tools/divrom.py          writes rtl/gen/ap68080_div_rom.svh
  tools/divrom.py check    ... is it up to date; and the bounds, over every divisor (numpy, some seconds)

d = D'/2^32, the divisor shifted to 1/2 <= d <= 1.  Entry i is a straight line below 1/d for d in [512 + i, 513 + i]/1024:
    rec = c0 - c1 * x, x = the part of the interval in front of d, in 2^-16, cut;   c0 in 2^-20 (21 bits), c1 in 2^-23 (15 bits)
rec is cut to 20 bits behind the point.  With 0 <= 1/d - rec <= e, n = N'/2^64 < 1 (else the quotient has more than 33 bits):
    q1 = floor(floor24(n) * rec * 2^16)         R1 = N' - q1 * D' * 2^16    0 <= R1 < L1 * D' * 2^16,  L1 = 1 + 2^16 e + 2^-7
    q2 = floor(floor23(R1/2^48) * rec * 2^16) + 1                           R1/D' - L2 < q2 <= R1/D' + 1,  L2 = 2^16 L1 e + 2^-6
The quotient floor(N'/D') is q1 * 2^16 + q2 or one less if L2 < 1; L1 < 2 keeps R1 in 49 bits and q2 in 17.
"""
import os, sys
from fractions import Fraction as F


def rom():
    out = []
    for i in range(512):
        m = F(1025 + 2 * i, 2048)                                      # the middle: the tangent there is below 1/d everywhere
        c1 = round(F(1, 1024) / m ** 2 * 2 ** 23)
        # the lowest point of 1/d + c1 x is near m; d there from the slope, and one step to each side does not matter
        low = min(1 / d + F(c1, 2 ** 23) * (d * 1024 - 512 - i) for d in (m + F(k, 2 ** 18) for k in range(-8, 9)))
        out.append((int((low - F(1, 2 ** 22)) * 2 ** 20), c1))         # 2^-22: x is cut, and the lowest point lies between the k
    return out


def check(r):
    import numpy as np
    c0, c1 = (np.array(c, dtype=np.int64) for c in zip(*r))
    e = 0.0
    for part in range(16):                                             # D' without its last 6 bits, which rec does not look at
        d = (1 << 25) + np.arange(part << 21, (part + 1) << 21, dtype=np.int64)
        i, x = d >> 16 & 511, d & 0xFFFF
        rec = (c0[i] << 19) - c1[i] * x >> 19
        assert (rec * (d * 64 + 63) <= 1 << 52).all(), 'rec above 1/d'
        assert rec.min() >= 0 and rec.max() < 1 << 21
        e = max(e, float(((1 << 46) / d - rec).max()) / 2 ** 20)       # (the quotient is exact to 2^-26 in a double)
    rec = (r[511][0] << 19) - r[511][1] * 65536 >> 19                  # D' = 2^32: the end of the last interval
    assert rec <= 1 << 20
    e = max(e, 1 - rec / 2 ** 20)
    l1 = 1 + 65536 * e + 2 ** -7
    l2 = 65536 * l1 * e + 2 ** -6
    assert l1 < 2 and l2 < 1
    print('DIVROM PASS: e = %.3f * 2^-20, L1 = %.4f, L2 = %.4f' % (e * 2 ** 20, l1, l2))


def main():
    os.chdir(os.path.dirname(os.path.abspath(__file__)) + '/..')
    r, name = rom(), 'rtl/gen/ap68080_div_rom.svh'
    assert all(0 < a < 1 << 21 and 0 < b < 1 << 15 for a, b in r)
    text = '// Written by tools/divrom.py: do not edit\n' + ''.join("rom[%d] = 36'h%09x;\n" % (i, a << 15 | b) for i, (a, b) in enumerate(r))
    if sys.argv[1:] == ['check']:
        if open(name).read() != text: raise SystemExit('DIVROM FAIL: %s is not what tools/divrom.py makes' % name)
        check(r)
    else: open(name, 'w').write(text)


main()

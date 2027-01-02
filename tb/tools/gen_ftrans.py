#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""FSIN, FCOS, FTAN and FSINCOS in the core (T072): the table of tb/asm/t_ftrans.s.
The bits come from the reference model (the program is assembled with DUMP=1 and prints what it gets); here every one is held
against the exact value (mpmath) in its precision and rounding mode, and its FPSR against the rule, before it goes into the file.
usage: VASM=... tb/tools/gen_ftrans.py        (writes tb/asm/t_ftrans.s from tb/tools/t_ftrans.in)"""
import os
import subprocess
import sys

import mpmath
from mpmath import mpf

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..'))
mpmath.mp.prec = 17000                  # the largest argument has 16384 bits in front of the point
VASM = os.environ.get('VASM', '/opt/amiga-cc/vbcc/bin/vasmm68k_mot')
TOP = 1 << 63
OPS = ['fsin', 'fcos', 'ftan', 'fsincos']


def ext(v):
    """A value as an extended number of 53 bits"""
    v = mpf(v)
    s, a = v < 0, abs(v)
    e = int(mpmath.floor(mpmath.log(a, 2)))
    m = int(mpmath.nint(a * mpf(2) ** (52 - e)))
    if m >> 53:
        m, e = m >> 1, e + 1
    return s << 15 | e + 16383, m << 11


def val(se, m):
    e = se & 0x7FFF
    return (-1) ** (se >> 15) * mpf(m) * mpf(2) ** (max(e, 1 if m >> 63 else 0) - 16383 - 63)


pi = mpmath.pi
special = [(0, 0), (0x8000, 0), (0x7FFF, 0), (0xFFFF, 0), (0x7FFF, 0xC000000123456800), (0xFFFF, 0x8000000123456800)]
tiny = [(0, 0x123456789ABCD800), (0x8000, 0x4000000000000000), (0x8000, 0x800), (0x0001, TOP), (0xBC00, 0xABCDEF0123456800),
        (0x3FBF, 0xFFFFFFFFFFFFF800)]
near = [ext(k * pi / 2) for k in (1, 2, -3, 4, 5, 10, 355, -100000, 1 << 40)]
plain = [ext(x) for x in ('0.1', '-0.5', '1', '-1', '1.5', '2.5', '-3.5', '5', '6', '1e-5', '-131071.99', '131072', '1048575.3', '-1e12', '1e22', '-1e300')]
plain += [ext(k * pi / 4) for k in (1, -1, 3, -5, 7, 9)] + [ext(mpf(k) * pi / 256) for k in (1, 127, 129)]
plain += [(0x3FC0, TOP), (0xBFC0, 0xFFFFFFFFFFFFF800), (0x3FFF, 0x4000000000000000), (0xC000, 0x01000089990ED000), (0x4009, 0x00FFFFBCBCFFF800)]      # (the last three are not normalised)
far = [(0x43FF, 0xFFFFFFFFFFFFF800), (0x4400, 0xC000000000000000), (0xFFFE, 0xFFFFFFFFFFFFF800)]
rows = []
for k, (group, xs) in enumerate((('special', special), ('tiny', tiny), ('near', near), ('plain', plain), ('far', far))):
    for i, x in enumerate(xs):
        for o in range(4):
            modes = range(12) if group == 'tiny' and i > 1 else sorted({0, 1 + (i + o) % 3, 4 + (i + o) % 4, 8 + (i + 2 * o) % 4})
            rows += [(group, x, o, m // 4 << 6 | m % 4 << 4) for m in modes]

for i in range(128):                    # every angle of the table (T: 256 a half turn), sine and cosine, in turns of the quadrants
    rows.append(('plain', ext((mpf(i) + mpf(i % 7 - 3) / 8 + 128 * (i % 5 - 2)) * pi / 256), 3, 0))


def write(name, results, dump):
    t = open('tb/tools/t_ftrans.in').read()
    lines = []
    for (g, (se, m), o, fpcr), r in zip(rows, results):
        w = [(o + 1) << 16 | fpcr, se << 16, m >> 32, m & 0xFFFFFFFF] + r
        lines.append('\tdc.l\t' + ','.join('$%X' % x for x in w))
    with open(name, 'w') as f:
        f.write('; Written by tb/tools/gen_ftrans.py from tb/tools/t_ftrans.in\n' + ('DUMP\tequ\t1\n' if dump else '') + t +
                'tab:\t\t\t\t\t; function | FPCR, operand, FPSR, result, cosine of FSINCOS\n' + '\n'.join(lines) + '\ntabe:\n')


os.makedirs('build/ftrans', exist_ok=True)
write('build/ftrans/dump.s', [[0] * 7] * len(rows), True)
subprocess.run([VASM, '-quiet', '-Fbin', '-m68040', '-no-opt', '-o', 'build/ftrans/dump.bin', 'build/ftrans/dump.s'], check=True)
assert os.path.getsize('build/ftrans/dump.bin') < 0xF100, 'the program reaches into the bench registers'
subprocess.run([sys.executable, 'tb/bin2hex.py', 'build/ftrans/dump.bin', 'build/ftrans/dump.hex'], check=True)
subprocess.run(['make', '-s', '-f', 'ref/Makefile', 'build/ref/ref_main'], check=True)
out = subprocess.run(['build/ref/ref_main', 'build/ftrans/dump.hex', 'x080', 'fint', 'ftrans'], capture_output=True, text=True).stdout
v = [int(x[6:], 16) for x in out.split('\n') if x.startswith('  log ')]
assert len(v) == 7 * len(rows), (len(v), len(rows), out[-300:])
results = [v[7 * i:7 * i + 7] for i in range(len(rows))]
worst = {}
for (g, (se, m), o, fpcr), r in zip(rows, results):
    prec = [53, 24, 53][fpcr >> 6]
    mode = fpcr >> 4 & 3
    x = val(se, m)
    inf, nan = se & 0x7FFF == 0x7FFF and not m, se & 0x7FFF == 0x7FFF and m
    exc, last = 0, None
    for f, w in (((o, r[1:4]),) if o < 3 else ((1, r[4:7]), (0, r[1:4]))):
        got = (w[0] >> 16, w[1] << 32 | w[2])
        assert w[0] & 0xFFFF == 0
        last = got
        if nan:
            exc |= 0 if m >> 62 & 1 else 0x4000
            assert got == (se, m | 1 << 62), (g, OPS[o], hex(se), hex(m), got)
            continue
        if inf:
            exc |= 0x2000
            assert got == (0x7FFF, (1 << 64) - 1 & ~0x7FF), got
            continue
        if not m:
            assert got == ((0x3FFF, TOP) if f == 1 else (se, 0)), (OPS[o], got)
            continue
        exc |= 0x200
        true = (mpmath.sin, mpmath.cos, mpmath.tan)[f](x)
        e = int(mpmath.floor(mpmath.log(abs(true), 2)))
        low = [-16383, -126, -1022][fpcr >> 6]
        if e < low:                                 # (extended: the FPU's least exponent is 0)
            exc |= 0x800
            e = low
        unit = mpf(2) ** (e - prec + 1)
        err = abs(val(*got) - true) / unit
        if g == 'far' and se & 0x7FFF > 0x43FF:     # no double is so large: any angle will do
            assert f == 2 or abs(val(*got)) <= 1
            continue
        limit = {'near': 1e6}.get(g, (1.6 if f == 2 else 0.6) if mode == 0 else 2.1 if f == 2 else 1.1)
        assert err <= limit, (g, OPS[o], mpmath.nstr(x, 20), hex(fpcr), mpmath.nstr(err, 10))
        worst[g, OPS[f], mode > 0] = max(worst.get((g, OPS[f], mode > 0), 0), err)
        assert (got[0] >> 15 == (true < 0)), (g, OPS[o])
        assert (got[1] & ((1 << 11) - 1 if prec == 53 else (1 << 40) - 1)) == 0
    z, n, i, nn = not last[1], last[0] >> 15, 0, last[0] & 0x7FFF == 0x7FFF
    acc = 0x80 * bool(exc & 0x6000) | 0x20 * bool(exc & 0x800) | 8 * bool(exc & 0x200)
    want = n << 27 | z << 26 | i << 25 | nn << 24 | exc | acc
    assert r[0] == want, (g, OPS[o], hex(se), hex(m), hex(fpcr), 'FPSR %08x, not %08x' % (r[0], want))
write('tb/asm/t_ftrans.s', results, False)
print('%d rows; largest errors in units of the last place:' % len(rows))
for k in sorted(worst):
    print('  %-8s %-6s %-16s %s' % (k[0], k[1], 'other modes' if k[2] else 'to nearest', mpmath.nstr(worst[k], 4)))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""T027: the FPU functions a 68040 leaves to software, run through the FPSP of 68040.library in the reference model,
against exact values from mpmath.

  tools/fpacc_ref.py run --bits 64|53 [--n 400] [--only fsin,...] [--limit 1.0] [--fix] [--sim simulator] [--save file]
  tools/fpacc_ref.py run --hw      the trigonometric functions in the core (T072), without a library: the model, or --sim
  tools/fpacc_ref.py plant         one bit of the library in the model's memory, one result by one unit: both must be found
  tools/fpacc_ref.py startup       what the library's start-up code does (also with a readable PCR)
  tools/fpacc_ref.py tool          sw/fixfpsp/FixFPSP in all the cases in which it must change nothing

The library is read from $LIB68040 (default ~/.cache/ap080-lib68040/68040.library-46.3); nothing of it is written outside
build/.  Without it the answer is SKIPPED (exit code 77).  Errors are in units of the last place of a double at the exact
value; a correctly rounded result has at most 0.5.  sw/fpacc/fpacc.s is the program in the model.
"""
import argparse, hashlib, math, os, random, struct, subprocess, sys
from collections import defaultdict
import mpmath
from mpmath import mp, mpf

LIB = os.environ.get('LIB68040', os.path.expanduser('~/.cache/ap080-lib68040/68040.library-46.3'))
DIR = 'build/fpacc/'
TOOL = 'sw/fixfpsp/FixFPSP'
BASE, TOOLBASE, RECS, CHUNK = 0x20000, 0x2C000, 0x40000, 2000       # (ref_main stops after 20 million instructions; FMOD can take 8,000)
SIN_A1 = 0x2782D                 # bits 23 to 16 of the sine's coefficient -1/6 in 46.3
INF, NAN = math.inf, math.nan
mp.prec = 300


# ------------------------------------------------------------------------------------------------- library, image, log
def library(name=None, at=BASE):
    """The hunks of the library, or of another file, behind each other from `at`, relocated."""
    d = open(name or LIB, 'rb').read()
    p = 0

    def long():
        nonlocal p
        p += 4
        return struct.unpack_from('>I', d, p - 4)[0]
    assert long() == 0x3F3 and long() == 0, 'not a hunk file'
    n = long()
    long(), long()
    size = [4 * (long() & 0x3FFFFFFF) for _ in range(n)]
    base = [at + sum(size[:i]) for i in range(n)]
    img = bytearray(sum(size))
    h = 0
    while h < n:
        t = long() & 0x3FFFFFFF
        if t in (0x3E9, 0x3EA):
            c = 4 * long()
            img[base[h] - at:base[h] - at + c] = d[p:p + c]
            p += c
        elif t == 0x3EB:
            long()
        elif t == 0x3EC:
            while c := long():
                to = base[long()]
                for _ in range(c):
                    o = base[h] - at + long()
                    struct.pack_into('>I', img, o, (struct.unpack_from('>I', img, o)[0] + to) & 0xFFFFFFFF)
        elif t == 0x3F2:
            h += 1
        else:
            raise SystemExit('hunk %x in the library: not handled' % t)
    return img


def init_code(lib):
    """The init function in the library's Resident (RTF_AUTOINIT)"""
    for p in range(0, len(lib), 2):
        if lib[p:p + 2] == b'\x4a\xfc' and struct.unpack_from('>I', lib, p + 2)[0] == BASE + p:
            table, = struct.unpack_from('>I', lib, p + 22)
            return struct.unpack_from('>I', lib, table - BASE + 12)[0]
    raise SystemExit('no Resident in the library')


def dbl(x):
    return struct.pack('>d', x)


def undbl(h, l):
    return struct.unpack('>d', struct.pack('>II', h, l))[0]


class Call:
    """One call: the routine's address in fpacc.s, the operands, what is expected."""
    def __init__(s, fn, group, code, a, b=0.0, k=0, exact=None, fpcr=0):
        s.fn, s.group, s.code, s.a, s.b, s.k, s.exact, s.fpcr = fn, group, code, a, b, k, exact, fpcr

    def rec(s):
        a = dbl(s.a) if isinstance(s.a, float) else s.a
        return struct.pack('>HH12s8sI', s.code, s.k & 0xFF, a, dbl(s.b), s.fpcr)


def model(calls, bits, poke=None, pcr=False, fix=0, check=0, nolib=False, sim=None, hw=False):
    """Fills in x, r, fpsr, traps, steps of every call; returns the long words of the start-up.
    fix: run FixFPSP so often before the calls; what it said, its return code and whether the library changed: `said`."""
    head = None
    prog = open(DIR + 'fpacc.bin', 'rb').read()
    global used, said
    used = lib = bytearray() if hw else library()
    if poke:
        lib[poke[0] - BASE] ^= poke[1]
    procs = []
    chunks = [calls[i:i + CHUNK] for i in range(0, len(calls), CHUNK)] or [[]]
    for i, c in enumerate(chunks):
        m = bytearray(RECS + 28 * CHUNK)
        m[:len(prog)] = prog
        m[BASE:BASE + len(lib)] = lib
        entry = 0 if nolib or hw else init_code(lib)
        if fix:
            t = library(TOOL, TOOLBASE)
            m[TOOLBASE:TOOLBASE + len(t)] = t
        struct.pack_into('>6I', m, 0x400, len(c), pcr, entry, TOOLBASE, fix, check)
        m[RECS:RECS + 28 * len(c)] = b''.join(x.rec() for x in c)
        name = '%simg%d_%d_%d.hex' % (DIR, os.getpid(), bits, i)
        with open(name, 'w') as f:
            f.write(bytes(m).hex('\n', 2) + '\n')
        # the core has FINT and FINTRZ in hardware, a 68040 has not
        arg = ['build/ref/ref_main', name, 'fp_bits=%d' % bits] + ['fint'] * (bits == 53) + ['x080'] * pcr + ['ftrans'] * hw
        if sim:                                  # the core itself; steps are clocks then
            arg = [sim, '+prog=' + name, '+timeout=2000000000', '+wait=0']
        out = subprocess.run(arg, capture_output=True, text=True).stdout.split('\n')
        os.remove(name)
        if out[-2].startswith('FAIL'):
            raise SystemExit('the model stopped: %s after %s' % (out[-2], out[:12]))
        v = [int(l[6:], 16) for l in out if l.startswith('  log ')]
        told = []
        while v and v[0] != 0xC0DE0027:           # FixFPSP: its text between the sums of the library before and behind
            n = next((i for i in range(2, len(v)) if v[i] >> 24 != 0x7E), len(v))
            told.append((bytes(x & 0xFF for x in v[2:n]).decode('latin1'), v[n], v[1] != v[n + 1]) if n + 1 < len(v) else ('no end', 99, True))
            v = v[n + 2:]
        if i == 0:
            said = told
        if not v:
            raise SystemExit('the model stopped: %s, FixFPSP said %s' % (out[-2:], told))
        if head is None:
            head = v[:12]
        if (head[1] == 0 and not pcr and not nolib and not hw) or not any(l.startswith('PASS') for l in out) or len(v) != 12 + 8 * len(c):
            raise SystemExit('the model stopped: %s, start-up %s, %d of %d calls' % (out[-2], [hex(x) for x in head], (len(v) - 12) // 8, len(c)))
        for j, x in enumerate(c):
            w = v[12 + 8 * j:20 + 8 * j]
            x.x, x.r, x.fpsr, x.traps, x.steps = w[:3], undbl(w[3], w[4]), w[5], w[6], w[7]
    return head


# --------------------------------------------------------------------------------------------------------- functions
def op(n):
    return 0x2000 + 32 * n


def with_prec(f):
    def g(x):
        with mp.workprec(1400 if abs(x) > 1e9 else 300):
            return +f(mpf(x))
    return g


def fmod(b, a):
    return mpmath.mpf(math.fmod(b, a))


def getexp(x):
    return mpf(math.frexp(x)[1] - 1)


# The FPSP reduces above 15 pi with a pi/2 of 66 bits, C90FDAA2 and 85A308D3, and below with a table of N pi/2 of about 88
# bits, on a 68040 too.  own_pi gives what a perfect calculation with that pi/2 gives.
PI2_LIB = mpf(0xC90FDAA2) / 2 ** 31 + mpf(0x85A308D3) / 2 ** 65


def own_pi(name, x):
    with mp.workprec(300):
        k = int(mpmath.nint(mpf(x) / PI2_LIB))
        r = mpf(x) - k * PI2_LIB
        if abs(x) < 15 * math.pi and k:
            se, _, m, y2 = struct.unpack_from('>HHQf', used, used.find(bytes.fromhex('c0040000c90fdaa22168c235')) + 16 * (k + 32))
            r = mpf(x) - mpf(m) * mpf(2) ** ((se & 0x7FFF) - 16446) * (-1) ** (se >> 15) - mpf(y2)
        k &= 3
        if name == 'ftan':
            return +(-mpmath.cot(r) if k & 1 else mpmath.tan(r))
        k += name == 'fcos'
        return +(mpmath.cos(r) if k & 1 else mpmath.sin(r)) * (-1) ** (k >> 1)


TRIG = [('small', -30, -4), ('medium', -4, 4), ('large', 4, 20), ('huge', 20, 62)]
WIDE = [('small', -30, -4), ('medium', -4, 4), ('large', 4, 20), ('huge', 20, 1000)]
EXPS = [('small', -30, -4), ('medium', -4, 3), ('large', 3, 9.4)]
LOGS = [('small', -1000, -4), ('medium', -4, 4), ('large', 4, 20), ('huge', 20, 1000)]
UNIT = [('small', -30, -4), ('medium', -4, -0.5), ('large', -0.5, 0)]
e_ = mpmath.e
pi2 = mpmath.pi / 2
# name: opmode, exact function, groups of 2^from .. 2^to, both signs, values at +0, -0, +inf, -inf, extra values
F = {
    'fsin': (0x0E, mpmath.sin, TRIG, 1, 0.0, -0.0, NAN, NAN, {}),
    'fcos': (0x1D, mpmath.cos, TRIG, 1, 1.0, 1.0, NAN, NAN, {}),
    'fsincos.s': (0x32, mpmath.sin, TRIG, 1, 0.0, -0.0, NAN, NAN, {}),
    'ftan': (0x0F, mpmath.tan, TRIG, 1, 0.0, -0.0, NAN, NAN, {}),
    'fasin': (0x0C, mpmath.asin, UNIT, 1, 0.0, -0.0, NAN, NAN, {1.0: +pi2, -1.0: -pi2, 1.5: NAN, -2.0: NAN}),
    'facos': (0x1C, mpmath.acos, UNIT, 1, +pi2, +pi2, NAN, NAN, {1.0: 0.0, -1.0: +mpmath.pi, 1.5: NAN, -2.0: NAN}),
    'fatan': (0x0A, mpmath.atan, WIDE, 1, 0.0, -0.0, +pi2, -pi2, {}),
    'fsinh': (0x02, mpmath.sinh, EXPS, 1, 0.0, -0.0, INF, -INF, {12000.0: INF, -12000.0: -INF}),
    'fcosh': (0x19, mpmath.cosh, EXPS, 1, 1.0, 1.0, INF, INF, {12000.0: INF, -12000.0: INF}),
    'ftanh': (0x09, mpmath.tanh, WIDE, 1, 0.0, -0.0, 1.0, -1.0, {}),
    'fatanh': (0x0D, mpmath.atanh, UNIT, 1, 0.0, -0.0, NAN, NAN, {1.0: INF, -1.0: -INF, 1.5: NAN, -2.0: NAN}),
    'fetox': (0x10, mpmath.exp, EXPS, 1, 1.0, 1.0, INF, 0.0, {12000.0: INF, -12000.0: 0.0, 1e300: INF, -1e300: 0.0}),
    'fetoxm1': (0x08, mpmath.expm1, EXPS, 1, 0.0, -0.0, INF, -1.0, {12000.0: INF, -12000.0: -1.0}),
    'ftwotox': (0x11, lambda x: mpf(2) ** x, EXPS, 1, 1.0, 1.0, INF, 0.0, {10.0: 1024.0, -3.0: 0.125, 17000.0: INF, -17000.0: 0.0}),
    'ftentox': (0x12, lambda x: mpf(10) ** x, EXPS[:2] + [('large', 3, 8.2)], 1, 1.0, 1.0, INF, 0.0, {2.0: 100.0, 5.0: 1e5, 22.0: 1e22, 5000.0: INF, -5000.0: 0.0}),
    'flogn': (0x14, mpmath.log, LOGS, 0, -INF, -INF, INF, NAN, {1.0: 0.0, -1.0: NAN}),
    'flognp1': (0x06, mpmath.log1p, WIDE, 0, 0.0, -0.0, INF, NAN, {-1.0: -INF, -2.0: NAN}),
    'flog10': (0x15, mpmath.log10, LOGS, 0, -INF, -INF, INF, NAN, {1.0: 0.0, 100.0: 2.0, 1000.0: 3.0, 1e15: 15.0, -1.0: NAN}),
    'flog2': (0x16, lambda x: mpmath.log(x, 2), LOGS, 0, -INF, -INF, INF, NAN, {1.0: 0.0, 1024.0: 10.0, 0.125: -3.0, -1.0: NAN}),
    'fgetexp': (0x1E, getexp, WIDE, 1, 0.0, -0.0, NAN, NAN, {}),
    'fgetman': (0x1F, lambda x: mpf(2 * math.frexp(x)[0]), WIDE, 1, 0.0, -0.0, NAN, NAN, {}),
    'fint': (0x01, lambda x: mpf(round(float(x))), WIDE, 1, 0.0, -0.0, INF, -INF, {0.5: 0.0, -0.5: -0.0, 1.5: 2.0, 2.5: 2.0}),
    'fintrz': (0x03, lambda x: mpf(math.trunc(float(x))), WIDE, 1, 0.0, -0.0, INF, -INF, {0.5: 0.0, -0.5: -0.0, 2.5: 2.0}),
}
DYAD = {'fmod': (0x21, math.fmod), 'frem': (0x25, math.remainder), 'fscale': (0x26, lambda b, a: mpf(b) * mpf(2) ** int(a))}
ROM = {0x00: +mpmath.pi, 0x0B: mpmath.log10(2), 0x0C: +e_, 0x0D: mpmath.log(e_, 2), 0x0E: mpmath.log10(e_), 0x0F: 0.0, 0x30: mpmath.log(2),
       0x31: mpmath.log(10), **{0x32 + i: mpf(10) ** (0 if not i else 1 << (i - 1)) for i in range(14)}}


def packed(sign, digits, e):
    """17 digits as text, a decimal exponent of 3 digits"""
    w = (sign << 31) | (e < 0) << 30 | int('%03d' % abs(e), 16) << 16 | int(digits[0])
    return struct.pack('>IQ', w, int(digits[1:], 16))


def corpus(n, only, seed):
    out = []
    for name, (o, f, groups, signs, p0, m0, pi, mi, extra) in F.items():
        if only and name not in only:
            continue
        rng = random.Random('%s %d' % (name, seed))
        g = with_prec(f)

        def add(group, x):
            out.append(Call(name, group, op(o), x, exact=g))
        for group, lo, hi in groups:
            for _ in range(n):
                x = 2.0 ** rng.uniform(lo, hi) if hi - lo < 100 else math.ldexp(1 + rng.random(), rng.randrange(lo, hi))
                add(group, -x if signs and rng.random() < .5 else x)
        if groups is TRIG:                       # the doubles next to a multiple of pi/2, where the reduction cancels
            for _ in range(n):
                k = int(2 ** rng.uniform(0, 19.3))
                x = float(k * pi2)
                for _ in range(rng.randrange(3)):
                    x = math.nextafter(x, INF)
                add('k*pi/2', x)
        if groups is LOGS or name == 'facos':
            for _ in range(n):                   # next to 1, where the result goes to 0
                x = 1 + (-1 if name == 'facos' or rng.random() < .5 else 1) * 2.0 ** rng.uniform(-50, -5)
                add('near 1', x)
        if name == 'flognp1':
            for _ in range(n):
                add('negative', -(1 - 2.0 ** rng.uniform(-40, -1)) if rng.random() < .5 else -2.0 ** rng.uniform(-30, -1))
        spec = {0.0: p0, INF: pi, -INF: mi, **extra}
        for x, v in spec.items():
            out.append(Call(name, 'special', op(o), float(x), exact=v))
        out.append(Call(name, 'special', op(o), -0.0, exact=m0))
        out.append(Call(name, 'special', op(o), NAN, exact=NAN))
        for x in (5e-324, 3e-310, 2.3e-308, -3e-310):       # denormal doubles and the smallest normal one
            if x > 0 or signs or name == 'flognp1':
                out.append(Call(name, 'denormal', op(o), x, exact=g))
    if only and 'fsincos.c' in only:             # (the RTL's own, T072: no library)
        rng = random.Random('fsincos.c %d' % seed)
        for group, lo, hi in TRIG:
            for _ in range(n):
                out.append(Call('fsincos.c', group, 0x4080, rng.choice((-1, 1)) * 2.0 ** rng.uniform(lo, hi), exact=with_prec(mpmath.cos)))
        for name in only:
            for _ in range(n):                   # all the other doubles
                x = rng.choice((-1, 1)) * math.ldexp(1 + rng.random(), rng.randrange(62, 1023))
                out.append(Call(name, 'to 2^1023', 0x4080 if name == 'fsincos.c' else op(F[name][0]), x,
                                exact=with_prec(mpmath.cos if name == 'fsincos.c' else F[name][1])))
    for name, (o, f) in DYAD.items():
        if only and name not in only:
            continue
        rng = random.Random('%s %d' % (name, seed))
        for group, lo, hi in (('small', 0, 4), ('medium', 4, 20), ('large', 20, 60), ('huge', 60, 900)):
            for _ in range(n):
                b = math.ldexp(rng.choice((-1, 1)) * (1 + rng.random()), rng.randrange(-20, 20))
                a = float(rng.randrange(-900, 900)) + rng.choice((0, .25, .75)) if name == 'fscale' else \
                    math.ldexp(rng.choice((-1, 1)) * (1 + rng.random()), math.frexp(b)[1] - 1 - rng.randrange(lo, hi))
                out.append(Call(name, group, op(o), a, b, exact=f(b, a)))
        S = {'fmod': [(0.0, 1.0, NAN), (1.0, INF, NAN), (INF, 1.5, 1.5), (3.0, -0.0, -0.0), (NAN, 1.0, NAN), (2.0, -4.0, -0.0)],
             'fscale': [(0.0, 1.5, 1.5), (INF, 1.5, NAN), (3.0, INF, INF), (3.0, -0.0, -0.0), (NAN, 1.0, NAN), (20000.0, 1.0, INF), (-20000.0, 1.0, 0.0)]}
        for a, b, v in S.get(name, S['fmod']):
            out.append(Call(name, 'special', op(o), a, b, exact=v))
    if not only or 'fmovecr' in only:
        for o, v in ROM.items():
            out.append(Call('fmovecr', 'constants', 0x3000 + 32 * o, float(o), exact=v))
    rng = random.Random(seed)
    if not only or 'packed-in' in only:
        for group, lo, hi in (('small', 0, 5), ('medium', 5, 40), ('large', 40, 300)):
            for _ in range(n):
                nd = rng.randrange(1, 18)
                digits = (str(rng.randrange(1, 10)) + ''.join(rng.choice('0123456789') for _ in range(nd - 1))).ljust(17, '0')
                s, e = rng.randrange(2), rng.choice((-1, 1)) * rng.randrange(lo, hi)
                out.append(Call('packed-in', group, 0x4000, packed(s, digits, e),
                                exact=(-1) ** s * mpf(int(digits)) * mpf(10) ** (e - 16)))
        out.append(Call('packed-in', 'special', 0x4000, packed(0, '0' * 17, 0), exact=0.0))
        out.append(Call('packed-in', 'special', 0x4000, packed(1, '0' * 17, 0), exact=-0.0))
        out.append(Call('packed-in', 'special', 0x4000, bytes.fromhex('7fff0000') + bytes(8), exact=INF))
        out.append(Call('packed-in', 'special', 0x4000, bytes.fromhex('ffff0000') + bytes(8), exact=-INF))
        out.append(Call('packed-in', 'special', 0x4000, bytes.fromhex('7fff0000') + b'\x40' + bytes(7), exact=NAN))
    if not only or 'packed-out' in only:
        for k in (17, 15, 6):
            for group, lo, hi in (('small', 0, 17), ('medium', 17, 130), ('large', 130, 1000)):
                for _ in range(n):
                    x = math.ldexp(rng.choice((-1, 1)) * (1 + rng.random()), rng.choice((-1, 1)) * rng.randrange(lo, hi))
                    out.append(Call('packed-out %d' % k, group, 0x4020, x, k=k))
        for _ in range(n):                       # what a program prints: 12.34 with 2 places behind the point
            out.append(Call('packed-out -2', 'medium', 0x4020, round(rng.uniform(-1e6, 1e6), rng.randrange(4)), k=-2))
        for x in (0.0, -0.0, INF, -INF, NAN, 1.0, 10.0, 1e15, 0.1, 5e-324, 1.7976931348623157e308):
            out.append(Call('packed-out 17', 'special' if x in (0, INF, -INF) or x != x else 'exact', 0x4020, x, k=17))
    if not only or 'memory' in only:             # the operand from memory, as (An)
        for o, name in ((0x4040, 'fsin'), (0x4060, 'fetox')):
            for _ in range(n):
                x = rng.uniform(-3, 3)
                out.append(Call(name + '.d (An)', 'medium', o, x, exact=with_prec(F[name][1])))
    return out


# -------------------------------------------------------------------------------------------------------- comparison
def ulp_of(e):
    return mpf(2) ** max(mpmath.frexp(e)[1] - 53, -1074)


def same(a, b):
    return (a != a and b != b) or (a == b and math.copysign(1, a) == math.copysign(1, b))


def judge(c):
    """(error in units of a double, or None; what is wrong, or None)"""
    if c.traps >> 16 == 0xFFFF:
        v = c.traps & 0xFFFF
        return None, 'hang' if v == 26 else 'wrong exception (vector %d)' % v
    if c.traps >> 8 & 0xFF:
        return None, 'wrong exception (48 to 54)'
    if c.code == 0x4020:
        return judge_packed(c)
    e = c.exact
    if callable(e):
        e = e(c.a)
    if isinstance(e, float) and (e != e or math.isinf(e) or e == 0):
        return None, None if same(c.r, e) else 'result %r, not %r' % (c.r, e)
    with mp.workprec(300):
        r = float(e)                             # rounded to nearest
        if math.isinf(r) or math.isinf(c.r) or c.r != c.r or (c.r == 0) != (r == 0):
            if abs(e) < mpf(2) ** -1022 and c.r == c.r and not math.isinf(c.r):
                return float(abs(mpf(c.r) - e) / ulp_of(e)), None
            return None, None if same(c.r, r) else 'result %r, not %r' % (c.r, r)
        return float(abs(mpf(c.r) - e) / ulp_of(e)), None


def judge_packed(c):
    w, lo = c.x[0], c.x[1] << 32 | c.x[2]
    x = c.a
    if x == 0 or x != x or math.isinf(x):
        want = (w >> 31 == (math.copysign(1, x) < 0)) and (x == 0 or (w >> 16 & 0x7FFF) == 0x7FFF) and bool(lo) == (x != x)
        return None, None if want or (x != x and lo) else 'packed %08x %016x for %r' % (w, lo, x)
    try:
        digits = '%d%016d' % (w & 15, int('%x' % lo))
        e = int('%x' % (w >> 16 & 0xFFF)) + 1000 * (w >> 12 & 15)
    except ValueError:
        return None, 'no decimal digits: %08x %016x for %r' % (w, lo, x)
    v = (-1) ** (w >> 31) * mpf(int(digits)) * mpf(10) ** ((-e if w >> 30 & 1 else e) - 16)
    c.v = v
    lead = math.floor(mpmath.log10(abs(mpf(x))))
    last = mpf(10) ** (lead - c.k + 1 if c.k > 0 else c.k)   # the last digit that was asked for
    c.dig = float(abs(v - mpf(x)) / last)
    if c.k > 0 and digits[c.k:].strip('0'):
        return None, 'more digits than asked for: %s for %r' % (digits, x)
    # the part of the error that the digits asked for do not explain, in units of the double
    return float(max(abs(v - mpf(x)) - last / 2, 0) / ulp_of(mpf(x))), None


def report(calls, bits, limit, save=None, hw=False):
    rows, bad, steps = defaultdict(list), defaultdict(list), defaultdict(list)
    digs, pis = defaultdict(list), defaultdict(list)
    exc = 0
    for c in calls:
        err, wrong = judge(c)
        if wrong:
            bad[c.fn].append((c, wrong))
        elif err is not None:
            rows[c.fn, c.group].append((err, c))
        if c.traps >> 16 != 0xFFFF:
            exc += (c.traps >> 16) + (c.traps & 0xFF)
            if c.group == 'medium':
                steps[c.fn].append(c.steps)
            if hw and c.traps:
                bad[c.fn].append((c, 'a trap: not in the core'))
            if c.traps == 0 and not hw and not (bits == 53 and c.fn in ('fint', 'fintrz')):
                bad[c.fn].append((c, 'no trap: the FPSP did not run'))
        if err is not None and not hw and c.group != 'denormal' and F.get(c.fn, [0] * 3)[2] is TRIG:
            e = own_pi(c.fn, c.a)
            pis[c.fn, c.group].append(float(abs(mpf(c.r) - e) / ulp_of(e)))
        if hasattr(c, 'dig'):
            digs[c.fn, c.group].append(c.dig)
    print('mantissa %d bits, %d calls, %d entries through vectors 11 and 55' % (bits, len(calls), exc))
    print('%-15s %-10s %5s %12s %9s %9s  %s' % ('function', 'arguments', 'n', 'largest', 'median', '99 %', 'worst at'))
    fail = 0
    for (fn, group), v in rows.items():
        v.sort(key=lambda t: t[0])
        e, w = v[-1]
        own = max(pis.get((fn, group), [INF]))
        if hw:                                                     # T072's limits; next to a multiple of pi/2 what a 68040 has at best
            limit, own = 1e6 if group == 'k*pi/2' else 3 if fn == 'ftan' else 1.5, INF
        out = e > limit and own > limit                            # (above by the FPSP's short pi only: a 68040 is no better)
        fail += out
        a = '%r' % w.a if isinstance(w.a, float) else w.a.hex()
        if w.code < 0x3000 and fn in DYAD:
            a += ', %r' % w.b
        d = digs.get((fn, group))
        print('%-15s %-10s %5d %12.4g %9.3f %9.3g  %s%s%s%s' % (
            fn, group, len(v), e, v[len(v) // 2][0], v[int(len(v) * .99)][0], a, '  ABOVE THE LIMIT' if out else '',
            '  (off by up to %.2f in the last digit, %d not rounded to nearest)' % (max(d), sum(x > .5001 for x in d)) if d else '',
            '  (against its own pi: %.4g)' % own if own < INF else ''))
    for fn, l in bad.items():
        print('WRONG %-12s %d:' % (fn, len(l)))
        seen = set()
        for c, w in l:
            k = (c.group, w.split(' ')[0])
            if k not in seen or c.group == 'special':
                print('      %s, %s: %s' % (c.group, c.a if isinstance(c.a, float) else c.a.hex(), w))
            seen.add(k)
    print('instructions (--sim: clocks) for one call (median, medium arguments): ' + ', '.join('%s %d' % (f, sorted(s)[len(s) // 2]) for f, s in steps.items()))
    nbad = sum(map(len, bad.values()))
    if save:
        with open(save, 'w') as f:
            for c in calls:
                f.write('%s;%s;%r;%r;%r;%08x;%08x;%d\n' % (c.fn, c.group, c.a, c.b, c.r, c.fpsr, c.traps, c.steps))
    print('FPACC %s: %d of %d groups above %g units, %d wrong results' % ('FAIL' if fail or nbad else 'PASS', fail, len(rows), limit, nbad))
    return fail or nbad


def plant():
    """Three faults that the comparison must find, and the same calls without a fault"""
    def bad(limit=1.0):
        res = [judge(c) for c in calls]
        return sum(w is not None for _, w in res), sum(e is not None and e > limit for e, _ in res)
    if hashlib.sha256(open(LIB, 'rb').read()).hexdigest() != '3759ffe74aad73bdaa08349a34f6118820e0820ac7d7f3d6069d5493306dbb28':
        print('PLANT SKIPPED: the place of the planted bit is known for 46.3 only')
        return 0
    calls = [c for c in corpus(200, ['fsin'], 1) if c.group in ('small', 'medium')]
    model(calls, 64)
    ok = [bad() == (0, 0)]
    c = calls[7]
    c.r = math.nextafter(c.r, INF if c.r > c.exact(c.a) else -INF)
    ok.append(bad() == (0, 1))
    model(calls, 64, poke=(SIN_A1, 1))           # bit 16 of 64 of the sine's coefficient -1/6
    ok.append(bad()[1] > 0)
    n = bad()[1]
    model(calls, 64, pcr=True)                   # the library refuses to start: every call must end in vector 11
    ok.append(all((c.traps == 0xFFFF000B) for c in calls) and bad() == (len(calls), 0))
    print('PLANT %s: no fault: nothing found %s; one result one unit away: found %s; one bit of a coefficient: found %s (%d of %d calls); no FPSP: found %s'
          % ('PASS' if all(ok) else 'FAIL', ok[0], ok[1], ok[2], n, len(calls), ok[3]))
    return 0 if all(ok) else 1


def tool():
    """FixFPSP: the cases in which it must not change anything, and the one in which it must"""
    lib = library()
    code = next(i for i in range(0, len(lib), 2) if lib[i:i + 8] == b'\xf2\x10\x48\x23\xf2\x3a\x48\xa3')
    red = next(i for i in range(0, len(lib), 2) if lib[i:i + 6] == b'\x00\x82\x5f\x00\x00\x00')
    cases = [('53 bits', dict(bits=53, fix=1), [(0, True, 'repaired. After: FSIN(100) = -0.50636564110975')]),
             ('twice', dict(bits=53, fix=2), [(0, True, 'repaired'), (0, False, 'already')]),
             ('CHECK', dict(bits=53, fix=1, check=1), [(5, False, 'WRONG')]),
             ('64 bits', dict(bits=64, fix=1), [(0, False, 'Nothing to do')]),
             ('no library', dict(bits=53, fix=1, nolib=True), [(10, False, 'No FPSP')])]
    for name, at in (('table of pi/2', lib.find(bytes.fromhex('c0040000c90fdaa22168c235')) + 700),
                     ('table of logarithms', lib.find(bytes.fromhex('3ffe0000fe03f80fe03f80fe')) + 2047), ('code', code + 13), ('2^63', red + 2)):
        cases.append(('one bit in the ' + name, dict(bits=53, fix=1, poke=(BASE + at, 1)), [(10, False, 'not one that')]))
    bad = 0
    for name, arg, want in cases:
        model([], **arg)
        ok = len(said) == len(want) and all(rc == w[0] and ch == w[1] and w[2] in text for (text, rc, ch), w in zip(said, want))
        bad += not ok
        print('%-32s %s  %s' % (name, 'ok  ' if ok else 'FAIL', ' // '.join('%s(%d)' % (t.replace('\n', ' '), rc) for t, rc, _ in said)))
    print('TOOL ' + ('FAIL' if bad else 'PASS'))
    return bool(bad)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('what', choices=('run', 'plant', 'startup', 'tool'))
    ap.add_argument('--bits', type=int, default=64)
    ap.add_argument('--n', type=int, default=400)
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--only', default='')
    ap.add_argument('--limit', type=float)
    ap.add_argument('--save')
    ap.add_argument('--sim', help='run on the core: the simulator that tb/build_sim.sh made (clocks in place of instructions)')
    ap.add_argument('--fix', action='store_true', help='run sw/fixfpsp/FixFPSP first')
    ap.add_argument('--hw', action='store_true', help='FSIN, FCOS, FSINCOS and FTAN of the core (T072), without a library, 53 bits')
    a = ap.parse_args()
    if a.hw:
        calls = corpus(a.n, a.only.split(',') if a.only else ['fsin', 'fcos', 'fsincos.s', 'fsincos.c', 'ftan'], a.seed)
        calls = [c for c in calls if not 0 < abs(c.a) < 2.2e-308]      # (their FMOVE.D into the register is the library's)
        model(calls, 53, sim=a.sim, hw=True)
        return 1 if report(calls, 53, 0, a.save, hw=True) else 0
    if not os.path.exists(LIB):
        print('SKIPPED: no 68040.library at %s; nothing was tested' % LIB)
        return 77
    if a.what == 'startup':
        for pcr in (False, True):
            h = model([], 53, pcr=pcr)
            print('PCR %s: result %08x, alert %08x, TC %x, ITT0 %08x, ITT1 %08x, DTT0 %08x, DTT1 %08x, CACR %08x, VBR %x, %d of 9 vectors in the library, AttnFlags %04x'
                  % (('readable' if pcr else 'an illegal instruction',) + tuple(h[1:11]) + (h[11] >> 16,)))
        return 0
    if a.what == 'tool':
        return tool()
    if a.what == 'plant':
        return plant()
    limit = a.limit or (1.0 if a.bits == 64 else 8.0)
    calls = corpus(a.n, [x for x in a.only.split(',') if x], a.seed)
    model(calls, a.bits, fix=a.fix, sim=a.sim)
    for text, rc, changed in said:
        print('FixFPSP: %sreturn code %d, the library in memory %s' % (text, rc, 'changed' if changed else 'as it was'))
    return 1 if report(calls, a.bits, limit, a.save) else 0


if __name__ == '__main__':
    os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    sys.exit(main())

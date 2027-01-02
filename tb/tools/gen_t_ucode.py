#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Generate T016's programs: python3 tb/tools/gen_t_ucode.py <name> > tb/asm/t_<name>.s    (names: PROGS below)

Every case loads all 16 registers and the flags with values that come from the checksum so far, runs the instruction under
test, stores all 16 registers and the flags, and adds them and the 256 bytes at DAT to the checksum.  DAT is centred on a
4 KB boundary, so many operands cross that or a 64-byte line.  The program runs twice, caches off and on.  The final
checksums were taken from the AP68040 (tb/ref040); the lock step (tb/run_lock.sh) names the instruction that goes wrong.

  a0-a2, a5-a7  in DAT      a3 = $18, a4 = -4, d1 = $20004: indexes      preset registers: the case's `pre`
"""
import random
import sys
import gen_t_ea as E
from gen_t_ea import Full, rnd

SUMS = {'mix': 0x4204B4D4, 'movem': 0xDF468974, 'bf': 0xF6E4D9E5, 'bcd': 0x751DFDB1, 'muldiv_mul': 0x5639FBFC, 'muldiv_div': 0xD6F4ACDD, 'cas': 0xC366762E, 'chk2': 0x25D51A68, 'move16': 0x24E04EE8, 'move16u': 0xD15FCAD9, 'frame': 0x6C19F324}
MID, DAT = 0x2000, 0x1F80
A = {'a0': MID, 'a1': MID - 0x22, 'a2': MID + 0x3B, 'a3': 0x18, 'a4': 0xFFFFFFFC, 'a5': MID - 0x10, 'a6': MID + 0x12, 'a7': MID + 0x20}
E.REG.update(A, d1=0x20004)
E.PTRS[:] = [MID - 0x40 + 8 * i for i in range(16)]
TAB, CC, OUT, CHK, STK = 0x1100, 0x1140, 0x1180, 0x1144, 0x1D00
CHUNK = 400 if sys.argv[1] == 'mix' else 700      # cases in 60 KB: the bench has registers at $F1xx of every 64 KB
out, cases = [], 0


def rel(lo, hi): return '$%04X' % (rnd.randrange(lo, hi) & 0xFFFF)


def ea(k, span=4):
	"""An operand as (mode, register, extension lines); at least span bytes of DAT from its address on."""
	t = MID + rnd.randrange(-60, 60)
	r = rnd.choice([0, 1, 2, 5, 6])
	brief = lambda: 'dc.w\t$%04X' % rnd.choice([0x1000, 0x1204, 0xC802, 0xC4FF, 0x10F0, 0xB0E8])
	full = lambda b: Full(b, [t], rnd.randrange(2), rnd.randrange(2), 3, rnd.choice([0, 0, 1, 2, 3]))
	if k == 'axf':
		while True:
			f = full('a%d' % r)
			if f.ok: return 6, r, f.lines()
	return {'dn': (0, rnd.randrange(8), []), 'ai': (2, r, []), 'aip': (3, r, []), 'apd': (4, r, []), 'sp': (rnd.choice([2, 3, 4]), 7, []),
	        'ad16': (5, r, ['dc.w\t' + rel(-40, 40)]), 'ax': (6, r, [brief()]), 'absw': (7, 0, ['dc.w\t$%04X' % t]), 'absl': (7, 1, ['dc.l\t$%X' % t]),
	        'pc16': (7, 2, ['dc.w\t' + rel(-256, 256)]), 'pcx': (7, 3, ['dc.w\t$%04X' % (0x1000 | rnd.randrange(-64, 64) & 0xFF)]),
	        'pcf': (7, 3, Full('pc', [t], 0, 0, 3, rnd.choice([0, 3])).lines() if k == 'pcf' else []),
	        'imm': (7, 4, None)}[k]


CALT = ['ai', 'ad16', 'ax', 'axf', 'absw', 'absl']
MALT = CALT + ['aip', 'apd', 'sp']
CTL = CALT + ['pc16', 'pcx', 'pcf']


def rn(n): return 'ad'[n < 8] + str(n % 8)


def case(name, *lines, pre={}, mem=()):
	"""pre: registers by number; mem: lines that change memory before."""
	global cases
	if cases % CHUNK == 0:
		if cases: out.append('\tjmp\tc%d' % (cases // CHUNK))
		out.append('\torg\t$%X\nc%d:' % (0x10000 * (1 + cases // CHUNK), cases // CHUNK))
	cases += 1
	out.append('\tjsr\tsetr.w\t\t; %s' % name)
	out.extend('\t' + l for l in mem)
	out.extend('\tmove.l\t#$%X,tab+%d.w' % (v & 0xFFFFFFFF, 4 * k) for k, v in pre.items())
	if pre or mem: out.append('\tmove.w\tcc.w,ccr')
	out.append('\tmovem.l\ttab.w,d0-a7')
	out.extend(l if ':' in l else '\t' + l for l in lines)
	out.append('\tmove.w\tccr,out+64.w\n\tmovem.l\td0-a7,out.w\n\tlea\tstk.w,sp\n\tjsr\tsum.w')


def op(w, m, size='W', mid=()):
	"""The lines of: operation word, words between, operand."""
	e = m[2] if m[2] is not None else ['dc.l\t$%08X' % val()] if size == 'L' else ['dc.w\t$%04X' % (val() & 0xFFFF)]
	return ['dc.w\t$%04X' % (w | m[0] << 3 | m[1])] + ['dc.w\t$%04X' % x for x in mid] + e


def val():
	"""A number that may matter."""
	r = rnd.randrange(8)
	if r == 0: return rnd.choice([1, 2, 3, 7, 10, 0x7F, 0x80, 0xFF, 0x7FFF, 0x8000, 0xFFFF, 0x10000, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0xFFFF8000])
	if r == 1: return 1 << rnd.randrange(32)
	if r == 2: return rnd.getrandbits(rnd.randrange(1, 33)) or 1
	if r == 3: return -rnd.getrandbits(rnd.randrange(1, 32)) & 0xFFFFFFFF or 5
	return rnd.getrandbits(32)


def movem():
	for z in (0, 1):
		for load in (0, 1):
			for k in (CTL + ['aip', 'sp'] if load else CALT + ['apd', 'sp']):
				for i in range(12):
					m = ea(k)
					if k == 'sp': m = (rnd.choice([2, 3 if load else 4]), 7, [])
					n = m[1]
					base = 0x80 >> n if m[0] == 4 else 0x100 << n      # -(An): bit 0 is a7
					mask = [0, 0xFFFF, base, 0xFFFF ^ base, base | base << 1 & 0xFFFF, 1, 0x8000][i] if i < 7 else \
					       rnd.getrandbits(16) & (rnd.getrandbits(16) if i & 1 else 0xFFFF)
					case('movem.%s %s %s %04X' % ('wl'[z], ['to', 'from'][load], k, mask), *op(0x4880 | load << 10 | z << 6, m, mid=[mask]))


def bf():
	names = ['tst', 'extu', 'chg', 'exts', 'clr', 'ffo', 'set', 'ins']
	for o in range(8):
		for w in range(1, 33):
			for reg in (0, 0, 0, 1):
				for bit in ([rnd.randrange(32)] if reg else [rnd.randrange(8)]):
					n = rnd.randrange(32)               # the offset as an immediate or in a register, any width value with these 5 bits
					offr, wr, src = rnd.sample([0, 2, 3, 4, 5, 6, 7], 3)
					do, dw = rnd.randrange(2), rnd.randrange(2)
					pre = {}
					if do: pre[offr] = (rnd.getrandbits(32) & ~31 | bit) if reg else 8 * rnd.randrange(-32, 32) + bit
					else: off = bit if reg else 8 * rnd.randrange(4) + bit
					if dw: pre[wr] = rnd.getrandbits(32) & ~31 | w & 31
					x = src << 12 | do << 11 | (offr if do else off) << 6 | dw << 5 | (wr if dw else w & 31)
					m = ea('dn' if reg else rnd.choice(CTL if o in (0, 1, 3, 5) else CALT))
					mem = []
					if rnd.randrange(3) == 0:           # a field of zeros, of ones, with one bit
						v = rnd.choice([0, 0, 0xFFFFFFFF, 1 << rnd.randrange(32)])
						if reg:
							if m[1] not in pre: pre[m[1]] = v
						else:
							t = MID + rnd.randrange(-40, 40)
							m = (7, 0, ['dc.w\t$%04X' % t])
							t += (pre[offr] if do else off) >> 3
							mem = ['move.l\t#$%X,$%X.w' % (v, t), 'move.l\t#$%X,$%X.w' % (rnd.choice([0, v]), t + 4)]
					if o == 7 and rnd.randrange(3) == 0 and src not in pre: pre[src] = rnd.choice([0, 0xFFFFFFFF, 1 << rnd.randrange(32), rnd.getrandbits(w)])
					case('bf%s %s o=%s w=%d' % (names[o], 'dn' if reg else 'mem', bit, w), *op(0xE8C0 | o << 8, m, mid=[x]), pre=pre, mem=mem)


def bcd():
	dig = lambda: rnd.randrange(10) << 4 | rnd.randrange(10) if rnd.randrange(4) else rnd.getrandbits(8)
	for i in range(420):
		x, y = rnd.randrange(8), rnd.randrange(8)
		pre = {x: rnd.getrandbits(24) << 8 | dig(), y: rnd.getrandbits(24) << 8 | dig()}
		k, n = [(0xC100, 'abcd'), (0x8100, 'sbcd')][i & 1]
		if i % 3: case('%s d' % n, 'dc.w\t$%04X' % (k | x << 9 | y), pre=pre)
		else:
			x, y = rnd.choice([0, 1, 2, 5, 6, 7]), rnd.choice([0, 1, 2, 5, 6, 7])
			mem = ['move.b\t#$%X,$%X.w' % (dig(), A['a%d' % r] - (2 if r == 7 else 1)) for r in (x, y)]
			case('%s -(a)' % n, 'dc.w\t$%04X' % (k | 8 | x << 9 | y), mem=mem)
	for i in range(120):
		m = ea((['dn'] * 6 + MALT)[i % 15])
		case('nbcd', *op(0x4800, m), pre={m[1]: rnd.getrandbits(24) << 8 | dig()} if m[0] == 0 else {})
	for i in range(160):
		x, y = rnd.choice([0, 1, 2, 5, 6, 7]), rnd.choice([0, 1, 2, 5, 6, 7])
		case('pack unpk'.split()[i & 1], 'dc.w\t$%04X,$%04X' % ((0x8180 if i & 1 else 0x8140) | (i >> 1 & 1) << 3 | x << 9 | y, rnd.choice([0, 0x3030, val() & 0xFFFF])))
	for i in range(40):                                   # a difference of 0 to 5 with a borrow between the digits
		x, y = rnd.sample(range(8), 2)
		v = rnd.randrange(15) << 4 | rnd.randrange(12, 16)
		case('sbcd d', 'dc.w\t$%04X' % (0x8100 | x << 9 | y), pre={x: rnd.getrandbits(24) << 8 | v + rnd.randrange(6), y: rnd.getrandbits(24) << 8 | v})


def muldiv(want, seed):
	rnd.seed(seed)                                        # one with which no divisor in memory is zero
	D = [k for k in MALT + CTL if k != 'sp'] + ['imm'] * 3
	def src(i, n):
		"""An operand that is not zero, and the lines that make it so."""
		k = 'dn' if i % 2 else rnd.choice(D)
		if k[:2] == 'pc' and i // 2 % 5 in (1, 3, 4): k = 'absw'      # code has words of zero
		m = ea(k)
		if k == 'dn':
			return (0, n, []), {n: val() | (rnd.getrandbits(5) << 16)}, []
		if k == 'imm': return m, {}, []
		if m[0] != 7 or m[1] > 1:                         # (what the address will be is not known here)
			return m, {}, []
		t = MID + rnd.randrange(-60, 60)
		return (7, 0, ['dc.w\t$%04X' % t]), {}, ['move.l\t#$%X,$%X.w' % (val() | 0x10001, t)]
	for i in range(1300):
		n, x, h = rnd.sample([0, 2, 3, 4, 5, 6, 7], 3)
		if rnd.randrange(12) == 0: h = x                  # Dh = Dl, Dr = Dq
		if rnd.randrange(16) == 0: x = n
		m, pre, mem = src(i, n)
		kind = i // 2 % 5
		if kind not in want: continue
		sg = rnd.randrange(2)
		if m[0] == 0 and kind in (1, 3, 4) and pre[n] & (0xFFFF if kind == 1 else 0xFFFFFFFF) == 0: pre[n] |= 1 + rnd.getrandbits(3)
		pre.setdefault(x, val())
		if kind == 0:   case('mul%s.w' % 'us'[sg], *op(0xC0C0 | sg << 8 | x << 9, m), pre=pre, mem=mem)
		elif kind == 1:
			if rnd.randrange(2) and x != n: pre[x] = rnd.getrandbits(31) * (pre.get(n, 0x4000) & 0xFFFF) >> 16 & 0xFFFFFFFF
			if m[2] is None: m = (7, 4, ['dc.w\t$%04X' % (val() & 0xFFFF or 1)])
			case('div%s.w' % 'us'[sg], *op(0x80C0 | sg << 8 | x << 9, m), pre=pre, mem=mem)
		else:
			q = rnd.randrange(2)
			if h not in pre: pre[h] = rnd.choice([0, 0xFFFFFFFF, val(), rnd.getrandbits(8), pre.get(n, 9) >> 1])
			case('%s%s.l%s' % (['mul', 'div', 'div'][kind - 2], 'us'[sg], ' 64' if q else ''),
			     *op(0x4C00 if kind == 2 else 0x4C40, m, 'L', [x << 12 | sg << 11 | q << 10 | h]), pre=pre, mem=mem)


def cas():
	for z in range(3):
		n = 1 << z
		for i in range(130):
			t = MID + rnd.randrange(-60, 60)
			c, u = rnd.randrange(8), rnd.randrange(8)
			k = MALT[i // 2 % 9] if i % 2 else 'absw'
			m, mem = ea(k), []
			if k == 'absw':                               # equal, or nearly
				m = (7, 0, ['dc.w\t$%04X' % t])
				mem = ['move.%s\t$%X.w,tab+%d.w' % ('bwl'[z], t, 4 * c + 4 - n)]
				if i % 8 == 0: mem += ['addq.%s\t#%d,tab+%d.w' % ('bwl'[z], rnd.randrange(1, 9), 4 * c + 4 - n)]
			case('cas.%s %s' % ('bwl'[z], k), *op(0x08C0 | (z + 1) << 9, m, mid=[u << 6 | c]), mem=mem)
	for z in (1, 2):
		n = 1 << z
		for i in range(130):
			t1 = MID + rnd.randrange(-60, 60)
			t2 = t1 + rnd.choice([0, n, -n, 1, 2, rnd.randrange(-40, 40)])
			r1, r2 = rnd.sample(range(8, 15), 2) if i % 3 else rnd.sample([0, 2, 3], 2)
			if i % 16 == 1: r2, t2 = r1, t1
			c1, c2, u1, u2 = rnd.choice([4, 5, 6, 7]), rnd.choice([4, 5, 6, 7]), rnd.randrange(8), rnd.randrange(8)
			l = lambda a, c: 'move.%s\t$%X.w,tab+%d.w' % ('bwl'[z], a, 4 * c + 4 - n)
			mem = [l(t1, c1)] * (i % 4 != 0) + [l(t2, c2)] * (i % 4 < 3)
			mem += ['move.l\t#$%X,tab+%d.w' % (t, 4 * r) for r, t in ((r1, t1), (r2, t2))]
			case('cas2.%s' % 'bwl'[z], 'dc.w\t$%04X,$%04X,$%04X' % (0x0CFC if z == 1 else 0x0EFC, r1 << 12 | u1 << 6 | c1, r2 << 12 | u2 << 6 | c2), mem=mem)


def chk2():
	for z in range(3):
		n, top = 1 << z, (1 << (8 << z)) - 1
		s = lambda v: (v & top) - (top + 1 if v & (top + 1 >> 1) else 0)
		for i in range(260):
			r = rnd.randrange(16)
			lo, hi = val() & top, val() & top
			v = rnd.choice([lo, hi, lo - 1, lo + 1, hi + 1, hi - 1, val(), rnd.randint(min(s(lo), s(hi)), max(s(lo), s(hi)))])
			if r >= 8 or rnd.randrange(2): v = s(v)
			t = MID + rnd.randrange(-60, 60)
			k = CTL[i % 9] if i % 3 == 0 else 'absw'
			m, mem, chk = ea(k), [], 0
			if k == 'absw':
				m = (7, 0, ['dc.w\t$%04X' % t])
				mem = ['move.%s\t#$%X,$%X.w' % ('bwl'[z], a, t + d) for a, d in ((lo, 0), (hi, n))]
				w = s(v) if r < 8 else v
				chk = s(lo) <= w <= s(hi) and rnd.randrange(2)       # CHK2 where it does not trap (T017)
			case('%s.%s %s' % ('chk2' if chk else 'cmp2', 'bwl'[z], k), *op(0x00C0 | z << 9, m, mid=[r << 12 | (0x800 if chk else 0)]), pre={r: v} if k == 'absw' else {}, mem=mem)


def move16(un=0):
	for i in range(150):
		at = lambda: MID + 16 * rnd.randrange(-6, 6) + (rnd.randrange(16) if un else 0)
		x, y = rnd.randrange(8), rnd.randrange(8)
		a, b = at(), at()
		if i % 2: case('move16 (a)+,(a)+', 'dc.w\t$%04X,$%04X' % (0xF620 | y, 0x8000 | x << 12), pre={8 + x: a, 8 + y: b} if x != y else {8 + x: a})
		else: case('move16 abs %d' % (i // 2 % 4), 'dc.w\t$%04X' % (0xF600 | i // 2 % 4 << 3 | y), 'dc.l\t$%X' % a, pre={8 + y: b})


def frame():
	for i in range(48):
		n = i % 8
		z = rnd.randrange(2)
		d = rnd.randrange(-0x60, 0x30)
		case('link%s a%d' % ('.wl'[z + 1], n), 'dc.w\t$%04X' % (0x4808 | n if z else 0x4E50 | n), 'dc.%s\t%d' % ('wl'[z], d))
		if n not in (3, 4): case('unlk a%d' % n, 'dc.w\t$%04X' % (0x4E58 | n))
	for i in range(40):
		b = 'b%d' % cases
		n = rnd.choice([0, 4, 8, -4, 2, 0x20, -0x40])
		case('rtd', 'pea\t%s' % b, 'dc.w\t$4E74,$%04X' % (n & 0xFFFF), 'nop', 'nop', '%s:' % b)
		b = 'b%d' % cases
		case('rtr', 'pea\t%s' % b, 'move.w\t#$%X,-(sp)' % rnd.getrandbits(16), 'rtr', 'nop', 'nop', '%s:' % b)
	for i in range(90):
		m = ea((['dn'] * 3 + MALT)[i % 12])
		case('tas', *op(0x4AC0, m), pre={m[1]: rnd.choice([0, 0x80, 0x7F, val() << 8 & 0xFFFFFFFF, val()])} if m[0] == 0 else {})
	for i in range(160):
		t = i % 4
		case('movep.%s %s' % ('wl'[t & 1], ['from', 'to'][t >> 1]), 'dc.w\t$%04X,%s' % (0x0108 | rnd.randrange(8) << 9 | t << 6 | rnd.choice([0, 1, 2, 5, 6, 7]), rel(-50, 50)))


def mix():
	"""Several instructions in a row on few registers and one piece of memory: results, flags and stores used at once."""
	D = [0, 2, 3, 4]
	d = lambda: rnd.choice(D)
	src = lambda: rnd.choice([(0, d(), []), (0, d(), []), ea(rnd.choice(['ai', 'ad16', 'absw', 'aip', 'apd']))])
	mem = lambda: ea(rnd.choice(['ai', 'ad16', 'ax', 'absw', 'absl', 'aip', 'apd']))
	ctl = lambda: ea(rnd.choice(['ai', 'ad16', 'ax', 'absw', 'absl']))
	def bfm():
		o = rnd.randrange(8)
		m = (0, d(), []) if rnd.randrange(2) else ctl()
		do = 0 if m[0] else rnd.randrange(2)
		return op(0xE8C0 | o << 8, m, mid=[d() << 12 | do << 11 | (d() if do else rnd.randrange(32)) << 6 | rnd.choice([rnd.randrange(32), 32 | d()])])
	def div():
		m = rnd.choice([(0, 1, []), (7, 4, ['dc.l\t$%X' % (val() or 1)])])
		return op(0x4C40, m, mid=[d() << 12 | rnd.randrange(4) << 10 | d()])
	z = lambda: rnd.randrange(3)
	def cas2():
		p, q = MID + rnd.randrange(-20, 20), MID + rnd.randrange(-20, 20)
		return ['lea\t$%X.w,a5' % p, 'lea\t$%X.w,a6' % q, 'dc.w\t$%04X,$%04X,$%04X' % (rnd.choice([0x0CFC, 0x0EFC]), 0xD000 | d() << 6 | d(), 0xE000 | d() << 6 | d())]
	pool = [bfm, bfm, bfm, div,
	        lambda: op(rnd.choice([0xC0C0, 0xC1C0]) | d() << 9, src()),
	        lambda: op(0x4C00, src(), 'L', [d() << 12 | rnd.randrange(4) << 10 | d()]),
	        lambda: op(0x08C0 | rnd.randrange(1, 4) << 9, mem(), mid=[d() << 6 | d()]),
	        lambda: op(0x00C0 | z() << 9, ctl(), mid=[d() << 12]),
	        cas2,
	        lambda: op(0x4AC0, rnd.choice([(0, d(), []), mem()])),
	        lambda: ['dc.w\t$%04X' % (rnd.choice([0xC100, 0x8100, 0xD180, 0x9180, 0xC108, 0x8108]) | rnd.choice([0, 2]) << 9 | rnd.choice([0, 2]))],
	        lambda: ['dc.w\t$%04X' % (0xE020 | d() << 9 | rnd.randrange(2) << 8 | z() << 6 | rnd.randrange(4) << 3 | d())],
	        lambda: op(rnd.choice([0xD000, 0x9000, 0x8000, 0xC000, 0xB000]) | d() << 9 | z() << 6, src(), 'L'),
	        lambda: op(rnd.choice([0xD100, 0x9100, 0x8100, 0xC100, 0xB100]) | d() << 9 | z() << 6, mem()),
	        lambda: op(rnd.choice([0x1000, 0x2000, 0x3000]) | d() << 9, src(), 'L'),
	        lambda: op(rnd.choice([0x1000, 0x2000, 0x3000]) | 2 << 6 | rnd.choice([0, 1, 2]) << 9, (0, d(), [])),
	        lambda: ['dc.w\t$%04X' % (0x6002 | rnd.randrange(2, 16) << 8), 'dc.w\t$%04X' % (rnd.choice([0x5280, 0x4680, 0x4840]) | d())],
	        lambda: ['dc.w\t$%04X' % (0x50C0 | rnd.randrange(16) << 8 | d())],
	        lambda: op(0x4C80 | z() % 2 << 6, ctl(), mid=[rnd.choice([0x0D, 0x18, 0x1C, 0x05])]),
	        lambda: op(0x4880 | z() % 2 << 6, ctl(), mid=[rnd.choice([0x0D, 0x18, 0x1C, 0x05])]),
	        lambda: ['dc.w\t$%04X,%s' % (0x0108 | d() << 9 | rnd.randrange(4) << 6 | rnd.choice([0, 1, 2]), rel(-20, 20))]]
	for i in range(600):
		l = [x for _ in range(14) for x in rnd.choice(pool)()]
		case('mix', *l, pre={k: val() for k in D if rnd.randrange(2)})


PROGS = {'mix': mix, 'movem': movem, 'bf': bf, 'bcd': bcd, 'muldiv_mul': lambda: muldiv((0, 2), 1), 'muldiv_div': lambda: muldiv((1, 3, 4), 1), 'cas': cas, 'chk2': chk2, 'move16': move16, 'move16u': lambda: move16(1), 'frame': frame}
name = sys.argv[1]
rnd.seed('T016 ' + name)
PROGS[name]()
out.append('\tjmp\tdone')                   # (every case resets the stack pointer: no subroutines here)
SUM1 = {'move16u': 0xA52A2465}                       # with X080 = 1, where that differs
print('''; generated by tb/tools/gen_t_ucode.py %s - do not edit
; SPDX-License-Identifier: GPL-2.0-or-later
; T016: %d cases''' % (name, cases))
print('''dat	equ	$%X
tab	equ	$%X			; registers before the instruction, 
cc	equ	$%X			; flags,
chk	equ	$%X			; the checksum,
out	equ	$%X			; registers and flags after it
stk	equ	$%X
	org	0
	dc.l	stk
	dc.l	start
	rept	254
	dc.l	unexp
	endr
start:	lea	stk.w,sp
	lea	$1080.w,a0		; the pointers of memory-indirect modes
	move.l	#$%X,d0
	moveq	#15,d1
p1:	move.l	d0,(a0)+
	addq.l	#8,d0
	dbf	d1,p1
	lea	dat.w,a0
	moveq	#63,d1
	move.l	#$12345678,d0
p2:	move.l	d0,(a0)+
	rol.l	#5,d0
	add.l	#$9E3779B9,d0
	dbf	d1,p2
	clr.l	chk.w
	bra	body

setr:	move.l	chk.w,d7
	lea	tab.w,a0
	moveq	#7,d6
s1:	rol.l	#7,d7
	add.l	#$9E3779B9,d7
	move.l	d7,(a0)+
	dbf	d6,s1
	move.l	#$20004,tab+4.w''' % (DAT, TAB, CC, CHK, OUT, STK, MID - 0x40))
for i in range(8): print('\tmove.l\t#$%X,(a0)+' % A['a%d' % i])
print('''	and.w	#$1F,d7
	move.w	d7,cc.w
	move.w	d7,ccr
	rts

sum:	move.l	chk.w,d7
	lea	out.w,a0
	move.w	64(a0),d6
	eor.w	d6,d7
	moveq	#15,d6
s2:	rol.l	#3,d7
	add.l	(a0)+,d7
	dbf	d6,s2
	lea	dat.w,a0
	rept	64
	rol.l	#5,d7
	add.l	(a0)+,d7
	endr
	move.l	d7,chk.w
	rts

unexp:	moveq	#99,d0
bad:	move.w	d0,$F100
fail:	move.w	#$BAD0,$F102
	bra.s	fail

body:	jmp	c0
done:	movec	cacr,d0
	tst.l	d0
	bne.s	twice
	move.l	#$80008000,d0		; again, with the caches
	movec	d0,cacr
	jmp	c0
twice:	move.l	chk.w,d7
	move.l	d7,$F104''')
if name in SUM1: print('''	btst	#3,$F2EB		; X080
	beq.s	x0
	cmp.l	#$%08X,d7
	bra.s	x1
x0:''' % SUM1[name])
print('''	cmp.l	#$%08X,d7
x1:	beq.s	good
	moveq	#1,d0
	bra.s	bad
good:	move.w	#$600D,$F102
stop:	bra.s	stop''' % SUMS[name])
print('\n'.join(out))

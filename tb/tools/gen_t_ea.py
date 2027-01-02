#!/usr/bin/env python3
"""Generate tb/asm/t_ea.s: T015's instructions with every addressing mode and size.

Every case is `jsr (a6)`, the instruction under test, `jsr sum-setr(a6)`.  (a6) sets the registers up, with data and flags taken
from the checksum so far; sum adds registers, flags and the 64 bytes at DAT to the checksum in d7.  So a wrong result
changes everything behind it; the lock step (tb/run_lock.sh) names the instruction.  The final checksum was taken from the
AP68040 (tb/ref040).  Full-format extension words are written as numbers: the assembler would choose its own form.

  a0-a2  DAT + $10, + $20, + $30      a3  DAT + $18, a4  $FFFFFFFC, d1  $00020004: indexes      d2, d3  data   d4  result
"""
import random
import sys

SUM = 0x17A437AF                            # python3 tb/tools/gen_t_ea.py > tb/asm/t_ea.s
rnd = random.Random(15)
DAT, PTR = 0x1000, 0x1080                   # data; pointers for memory-indirect modes, never written
REG = {'a0': DAT + 0x10, 'a1': DAT + 0x20, 'a2': DAT + 0x30, 'a3': DAT + 0x18, 'a4': 0xFFFFFFFC, 'd1': 0x00020004}
EVEN = [DAT + k for k in range(0, 0x30, 2)]
PTRS = [DAT + k for k in range(0, 0x40, 4)]
out, cases = [], 0


def s16(v): return v - 0x10000 if v & 0x8000 else v


def words(v, n): return ['$%04X' % (v >> 16 & 0xFFFF)] * (n == 3) + ['$%04X' % (v & 0xFFFF)] * (n >= 2)


class Full:
	"""A full-format operand as text: extension words with the outer displacement that leads to one of the targets; ok = 0 if the form reaches none."""
	def __init__(self, base, targets, bs, is_, bdz, iis):
		self.ok = False
		for _ in range(3000):
			target = rnd.choice(targets)
			idx, long_, sc = rnd.choice(['a3', 'a4', 'd1']), rnd.randrange(2), rnd.randrange(4)
			x = 0 if is_ else ((REG[idx] if long_ else s16(REG[idx] & 0xFFFF)) << sc) & 0xFFFFFFFF
			post, n = iis >= 5, iis & 3
			p = rnd.randrange(16)
			first = target if iis == 0 else PTR + 4 * p
			off = target - PTRS[p] - (x if post else 0)
			self.od = off & 0xFFFFFFFF
			if n == 1 and self.od: continue
			if n == 2 and self.od != s16(off & 0xFFFF) & 0xFFFFFFFF: continue
			self.pc = base == 'pc' and not bs
			self.bd = (first - (0 if self.pc or bs else REG[base]) - (0 if post else x)) & 0xFFFFFFFF
			if not self.pc:
				if bdz == 1 and self.bd: continue
				if bdz == 2 and self.bd != s16(self.bd & 0xFFFF) & 0xFFFFFFFF: continue
			elif bdz != 3: continue
			self.ext = 0x100 | (idx[0] == 'a') << 15 | int(idx[1]) << 12 | long_ << 11 | sc << 9 | bs << 7 | is_ << 6 | bdz << 4 | iis
			self.n, self.bdz, self.ok = n, bdz, True
			return

	def lines(self):
		l = ['dc.w\t$%04X' % self.ext]
		if self.pc: l.append('dc.l\t$%X-(*-2)' % self.bd)
		elif self.bdz > 1: l.append('dc.w\t' + ','.join(words(self.bd, self.bdz)))
		if self.n > 1: l.append('dc.w\t' + ','.join(words(self.od, self.n)))
		return l


# an operand: (mode, register, extension lines)
def src_modes():
	t = DAT + 4 * rnd.randrange(12)
	i = lambda base: Full(base, [t], 0, 0, 3, rnd.choice([0, 0, 3, 7]))
	return {'dn': (0, 3, []), 'an': (1, 1, []), 'ai': (2, 0, []), 'aip': (3, 0, []), 'apd': (4, 0, []),
	        'ad16': (5, 0, ['dc.w\t$%04X' % (rnd.randrange(-16, 32) & 0xFFFF)]), 'ax': (6, 0, ['dc.w\t$%04X' % rnd.choice([0x1000, 0x1204, 0xC802, 0xC4FF, 0x10F0])]),
	        'axf': (6, 0, i('a0').lines()), 'absw': (7, 0, ['dc.w\t$%04X' % t]), 'absl': (7, 1, ['dc.l\t$%X' % (t + 1)]),
	        'pc16': (7, 2, ['dc.w\t$%04X' % (rnd.randrange(-256, 256) & 0xFFFF)]), 'pcx': (7, 3, ['dc.w\t$%04X' % (0x1000 | rnd.randrange(-64, 64) & 0xFF)]),
	        'pcf': (7, 3, i('pc').lines()), 'imm': (7, 4, None)}
def dst_modes():
	t = DAT + 4 * rnd.randrange(12)
	return {'dn': (0, 4, []), 'ai': (2, 1, []), 'aip': (3, 1, []), 'apd': (4, 1, []), 'ad16': (5, 1, ['dc.w\t$%04X' % (rnd.randrange(-24, 24) & 0xFFFF)]),
	        'ax': (6, 1, ['dc.w\t$%04X' % rnd.choice([0x1000, 0x1204, 0xC802, 0xC4FF, 0x10F0])]),
	        'axf': (6, 1, Full('a1', [t], 0, 0, 3, rnd.choice([0, 0, 3, 7])).lines()), 'absw': (7, 0, ['dc.w\t$%04X' % (t + 1)]), 'absl': (7, 1, ['dc.l\t$%X' % t])}
CTL = ('ai', 'ad16', 'ax', 'axf', 'absw', 'absl', 'pc16', 'pcx', 'pcf')


def ext_of(m, size):
	if m[2] is not None: return m[2]
	return ['dc.l\t$%08X' % rnd.getrandbits(32)] if size == 'L' else ['dc.w\t$%04X' % (rnd.getrandbits(8) if size == 'B' else rnd.getrandbits(16))]


def case(name, *lines):
	global cases
	cases += 1
	out.append('\tjsr\t(a6)\t\t; %s' % name)
	out.extend('\t' + l for l in lines)
	out.append('\tjsr\tsum-setr(a6)')


def one(name, op, m, size='W', mid=()):
	"""op | EA, words between (immediate), the EA's words."""
	case(name, 'dc.w\t$%04X' % (op | m[0] << 3 | m[1]), *mid, *ext_of(m, size))


def imm(z):
	return ['dc.l\t$%08X' % rnd.getrandbits(32)] if z == 'L' else ['dc.w\t$%04X' % (rnd.getrandbits(8) if z == 'B' else rnd.getrandbits(16))]


def modes_block():
	Z = {'B': 0, 'W': 1, 'L': 2}
	# <ea> to a register, and compare
	for z in 'BWL':
		for n, b in dict(add=0xD000, sub=0x9000, **{'and': 0xC000, 'or': 0x8000, 'cmp': 0xB000}).items():
			for k, m in src_modes().items():
				if k == 'an' and (z == 'B' or n in ('and', 'or')): continue
				one('%s.%s %s,d4' % (n, z, k), b | 4 << 9 | Z[z] << 6, m, z)
		for k, m in src_modes().items():
			if k != 'an' or z != 'B': one('tst.%s %s' % (z, k), 0x4A00 | Z[z] << 6, m, z)
	for z, o in (('W', 0), ('L', 1)):
		for n, b in dict(adda=0xD0C0, suba=0x90C0, cmpa=0xB0C0).items():
			for k, m in src_modes().items(): one('%s.%s %s,a2' % (n, z, k), b | 2 << 9 | o << 8, m, z)
		for k, m in src_modes().items(): one('movea.%s %s,a2' % (z, k), 0x3440 if z == 'W' else 0x2440, m, z)
	for k, m in src_modes().items():
		if k == 'an': continue
		one('btst d3,%s' % k, 0x0700, m, 'B')
		one('move %s,ccr' % k, 0x44C0, m)
		if k != 'imm': one('btst #n,%s' % k, 0x0800, m, 'B', imm('B'))
	# to <ea>, and read, change, write
	for z in 'BWL':
		ops = [('%s d3' % n, b | 3 << 9 | 1 << 8, ()) for n, b in dict(add=0xD000, sub=0x9000, **{'and': 0xC000, 'or': 0x8000, 'eor': 0xB000}).items()]
		ops += [('%s #' % n, b, 1) for n, b in dict(ori=0, andi=0x200, subi=0x400, addi=0x600, eori=0xA00, cmpi=0xC00).items()]
		ops += [('addq', 0x5000 | rnd.randrange(8) << 9, ()), ('subq', 0x5100 | rnd.randrange(8) << 9, ()),
		        ('negx', 0x4000, ()), ('clr', 0x4200, ()), ('neg', 0x4400, ()), ('not', 0x4600, ())]
		for n, b, i in ops:
			for k, m in dst_modes().items():
				if k == 'dn' and n in ('add d3', 'sub d3', 'and d3', 'or d3'): continue       # ADDX, SUBX, ABCD, SBCD
				one('%s.%s %s' % (n, z, k), b | Z[z] << 6, m, z, imm(z) if i else ())
			if n in ('addq', 'subq') and z != 'B': one('%s.%s an' % (n, z), b | Z[z] << 6, (1, 2, []))
	for c in range(16):
		k, m = rnd.choice(list(dst_modes().items()))
		one('scc %d %s' % (c, k), 0x50C0 | c << 8, m)
	for k, m in dst_modes().items():
		one('seq %s' % k, 0x57C0, m)
		one('move ccr,%s' % k, 0x42C0, m)
		for t, n in enumerate(('bchg', 'bclr', 'bset'), 1):
			one('%s d3,%s' % (n, k), 0x0700 | t << 6, m)
			one('%s #n,%s' % (n, k), 0x0800 | t << 6, m, 'B', imm('B'))
		if k != 'dn':
			for t in range(8): one('shift %d %s' % (t, k), 0xE0C0 | t << 8, m)
	# MOVE
	for z, o in (('B', 1), ('W', 3), ('L', 2)):
		for k in src_modes():
			if k == 'an' and z == 'B': continue
			for l in dst_modes():
				a, b = src_modes()[k], dst_modes()[l]
				case('move.%s %s,%s' % (z, k, l), 'dc.w\t$%04X' % (o << 12 | b[1] << 9 | b[0] << 6 | a[0] << 3 | a[1]), *ext_of(a, z), *b[2])
	# addresses
	for k in CTL:
		one('lea %s,a2' % k, 0x45C0, src_modes()[k])
		case('pea %s' % k, 'dc.w\t$%04X' % (0x4840 | src_modes()[k][0] << 3 | src_modes()[k][1]), *(lambda m: m[2])(src_modes()[k]), 'move.l\t(sp)+,d4')


def full_block():
	"""Every combination of the full format, as a source, a destination and both."""
	n = 0
	for bs in (0, 1):
		for is_ in (0, 1):
			for bdz in (1, 2, 3):
				for iis in (0, 1, 2, 3) + (() if is_ else (5, 6, 7)):
					for base in ('a0', 'a1', 'pc'):
						f = lambda b=base: Full(b, EVEN, bs, is_, bdz, iis)
						e = f()
						if not e.ok: continue
						n += 1
						t = '%s bs=%d is=%d bd=%d i/is=%d' % (base, bs, is_, bdz, iis)
						m = (7, 3) if base == 'pc' else (6, int(base[1]))
						z, o = rnd.choice([('W', 3), ('L', 2)])
						case('move.%s (%s),d4' % (z, t), 'dc.w\t$%04X' % (o << 12 | 4 << 9 | m[0] << 3 | m[1]), *e.lines())
						case('lea (%s),a2' % t, 'dc.w\t$%04X' % (0x45C0 | m[0] << 3 | m[1]), *f().lines())
						if base == 'pc': continue
						case('move.%s d3,(%s)' % (z, t), 'dc.w\t$%04X' % (o << 12 | m[1] << 9 | m[0] << 6 | 3), *f().lines())
						case('add.%s d3,(%s)' % (z, t), 'dc.w\t$%04X' % ((0xD740 if z == 'W' else 0xD780) | m[0] << 3 | m[1]), *f().lines())
						g = Full('a1', EVEN, 0, rnd.randrange(2), 3, rnd.choice([3, 2, 1]))
						case('move.%s (%s),(a1 %X)' % (z, t, g.ext), 'dc.w\t$%04X' % (o << 12 | 1 << 9 | 6 << 6 | m[0] << 3 | m[1]), *f().lines(), *g.lines())
	return n


def jumps_block():
	"""JMP and JSR through every control mode, each to a place of its own."""
	for i in range(18):
		k, op = CTL[i // 2], 0x4EC0 if i % 2 else 0x4E80
		t, back = 'j%d' % i, 'k%d' % i
		x = {'ai': ['lea\t%s,a0' % t, 'dc.w\t$%04X' % (op | 0x10)], 'ad16': ['lea\t%s-6,a0' % t, 'dc.w\t$%04X,6' % (op | 0x28)],
		     'ax': ['lea\t%s-12,a0' % t, 'dc.w\t$%04X,$1204' % (op | 0x30)],
		     'axf': ['move.l\t#%s-8,$10FC' % t, 'dc.w\t$%04X,$0162,$%04X,8' % (op | 0x30, 0x10FC - REG['a0'])],     # ([bd,a0],8)
		     'absw': ['dc.w\t$%04X,%s' % (op | 0x38, t)], 'absl': ['dc.w\t$%04X' % (op | 0x39), 'dc.l\t%s' % t],
		     'pc16': ['dc.w\t$%04X,%s-*' % (op | 0x3A, t)], 'pcx': ['dc.w\t$%04X,$1000+((%s-*-6)&$FF)' % (op | 0x3B, t)],
		     'pcf': ['dc.w\t$%04X,$0170' % (op | 0x3B), 'dc.l\t%s-(*-2)' % t]}[k]
		body = x + ['bra\t%s' % back, 'moveq\t#%d,d4' % i, '%s:\taddq.l\t#%d,d4' % (t, i % 8 + 1), 'rts' if op == 0x4E80 else 'bra\t%s' % back, '%s:' % back]
		global cases
		cases += 1
		out.append('\tjsr\t(a6)\t\t; %s %s' % ('jmp' if i % 2 else 'jsr', k))
		out.extend(l if ':' in l else '\t' + l for l in body)
		out.append('\tjsr\tsum-setr(a6)')


# the same register twice, and the stack pointer
HAND = '''move.%s a0,-(a0)|move.%s a0,(a0)+|move.%s a0,(a0)|move.%s (a0)+,(a0)+|move.%s -(a0),-(a0)|move.%s (a0)+,-(a0)|move.%s -(a0),(a0)+
move.%s (a0)+,4(a0)|move.%s -(a0),4(a0)|move.%s (a0)+,(4,a0,d1.w)|movea.%s (a0)+,a0|movea.%s -(a0),a0|movea.%s 4(a0),a0|adda.%s (a0)+,a0|adda.%s -(a0),a0
suba.%s (a0)+,a0|suba.%s a0,a0|adda.%s a0,a0|cmpa.%s (a0)+,a0|cmpa.%s -(a0),a0|cmpm.%s (a0)+,(a0)+|cmpm.%s (a0)+,(a1)+|addx.%s -(a0),-(a0)|addx.%s -(a0),-(a1)
subx.%s -(a0),-(a0)|subx.%s -(a1),-(a0)|addx.%s d3,d4|subx.%s d3,d4|addx.%s d3,d3|subx.%s d3,d3|move.%s d3,-(sp)|move.%s 4(sp),d4|clr.%s -(sp)|add.%s d3,-4(sp)
move.%s (sp)+,d4|move.%s (sp)+,(sp)+|move.%s -(sp),(a1)+|move.%s sp,(a1)|adda.%s d3,a2|suba.%s #-2,a2|suba.%s d3,a2'''
ONCE = '''lea (a0,a0.l*2),a0|lea 4(sp),sp|pea (sp)|pea 4(sp)|move.l sp,-(sp)|move.l (sp),sp|move.b d3,-(sp)|move.b (sp)+,d4|add.b d3,-(sp)|move.b (sp)+,(sp)+
exg d3,d4|exg d4,d3|exg d3,d3|exg a0,a1|exg a1,a1|exg d3,a0|exg d3,sp|exg sp,a2|swap d3|ext.w d3|ext.l d3|extb.l d3|addq.l #8,sp|subq.w #2,sp|move.w d3,ccr|or #$15,ccr|and #$0E,ccr|eor #$1F,ccr
addq.l #4,a0|nop|move.l (sp)+,sp|moveq #-128,d4|moveq #0,d4|moveq #127,d4|cmpm.b (sp)+,(sp)+|addx.b -(sp),-(sp)|st (sp)+|sf -(sp)|bset #6,(sp)+|asl.w -(sp)'''


def hand_block():
	l = [h % z for h in HAND.replace('\n', '|').split('|') for z in 'bwl' if not (z == 'b' and (' a0,' in h or h.startswith(('movea', 'adda', 'suba', 'cmpa')) or ' sp,' in h))]
	for h in l + ONCE.replace('\n', '|').split('|'):
		op, _, a = h.partition(' ')
		case(h, 'lea\tdat+$28,sp', op + ('\t' + a if a else ''), 'move.l\tsp,a3', 'move.l\ta5,sp')
	for z in 'bwl':
		for n in ('asl', 'asr', 'lsl', 'lsr', 'rol', 'ror', 'roxl', 'roxr'):
			for c in ('d3', 'd1', '#1', '#8', '#%d' % rnd.randrange(2, 8)): case('%s.%s %s,d4' % (n, z, c), '%s.%s\t%s,d4' % (n, z, c))


if __name__ == '__main__':                 # (gen_t_ucode.py uses the addressing modes)
	out.append('c0:\tmove.l\tsp,a5')
	jumps_block()                               # first: a jump to an abs.W address
	hand_block()
	modes_block()
	nfull = full_block()
	out.append('\trts')
	print('''; generated by tb/tools/gen_t_ea.py - do not edit
; SPDX-License-Identifier: GPL-2.0-or-later
; T015: %d cases: every addressing mode with every size, %d forms of the full extension word, each register used twice
dat	equ	$%X
ptr	equ	$%X
	org	0
	dc.l	$1F00
	dc.l	start
	rept	254
	dc.l	unexp
	endr
	org	$2000
start:	moveq	#0,d7
	lea	ptr,a0			; ptr[i] = dat + 4 i
	move.l	#dat,d0
	moveq	#15,d1
p1:	move.l	d0,(a0)+
	addq.l	#4,d0
	dbf	d1,p1
	bra	body

setr:	move.l	d7,d3
	rol.l	#7,d3
	move.l	d7,d4
	eor.l	#$8091A2B3,d4
	move.l	d3,d2
	not.l	d2
	lea	dat+$10,a0
	lea	dat+$20,a1
	lea	dat+$30,a2
	lea	dat+$18,a3
	move.l	#-4,a4
	move.l	#$00020004,d1
	move.w	d7,ccr
	rts

sum:	move.w	ccr,d6
	eor.w	d6,d7
	rol.l	#3,d7
	add.l	d3,d7
	rol.l	#3,d7
	add.l	d4,d7
	rol.l	#3,d7
	move.l	a0,d6
	add.l	d6,d7
	rol.l	#3,d7
	move.l	a1,d6
	add.l	d6,d7
	rol.l	#3,d7
	move.l	a2,d6
	add.l	d6,d7
	rol.l	#3,d7
	move.l	a3,d6
	add.l	d6,d7
	lea	dat,a0
	moveq	#15,d6
s1:	rol.l	#5,d7
	add.l	(a0)+,d7
	dbf	d6,s1
	rts

unexp:	moveq	#99,d0
bad:	move.w	d0,$F100
fail:	move.w	#$BAD0,$F102
	bra.s	fail

body:	lea	setr,a6
	moveq	#1,d5			; twice: caches off, on
again:	tst.l	d5
	bne.s	go
	move.l	#$80008000,d0
	movec	d0,cacr
go:	bsr	c0
	dbf	d5,again
	move.l	d7,$F104
	moveq	#1,d0
	cmp.l	#$%08X,d7
	bne	bad
	move.w	#$600D,$F102
stop:	bra.s	stop
''' % (cases, nfull, DAT, PTR, SUM))
	print('\n'.join(out))

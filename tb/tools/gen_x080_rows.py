#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Programs for the 68080's integer additions out of the reference model's unit tests (ref/test_x080.cpp, whose expected
values are from the manual): one program per row of doc/ISA.md 3.1, tb/asm/t_x080_<row>.s, and t_x080_off.s for X080 = 0.

usage: make -f ref/Makefile build/ref/test_x080 && build/ref/test_x080 dump | tb/tools/gen_x080_rows.py
"""
import os
import re
import sys

ROWS = [                                 # tests by the start of their name; else 'have': what the AP68040 has as well
    ('moviw', 'MOVIW'), ('perm', 'PERM'), ('movex', 'MOVEX'), ('moveh', 'MOVEH'), ('move2', 'MOVE2'), ('clr8', 'CLR'), ('touch', 'TOUCH'),
    ('breg', r'(MOVEA|MOVE|ADDQ|SUBQ|CMP)\.L .*\bb\d|MOVEA.L a1|LEA'), ('mac', r'M\w*A+C\b|MULU|MOVEC (d0,)?acc'),
]
# LOAD (a7)+ reads above $7FFF, where a word address does not reach; t_m16u has MOVE16; PCR: T043; VBR is the program's here; no FPU registers here
SKIP = r'LOAD \(a7\)\+|MOVE16|MOVEC (pcr|d0,pcr|vbr|d1,pcr)|PCR|FMOVE'
HEAD = r'''; SPDX-License-Identifier: GPL-2.0-or-later
; %s
; Written by tb/tools/gen_x080_rows.py from ref/test_x080.cpp.
; Each test: registers and memory loaded, its instruction at CODE between ILLEGALs, everything compared behind it.  Failure
; number = the test; the bench logs what (1 vector, 2 PC, 3 SR, 4 A7, 5 the rest of memory, 8 and 9 accumulators, $1xx long word
; xx of the block, else an address), got, expected.  On a core with the other X080: passes at once.
X080	equ	%d
CODE	equ	$1000
BUF	equ	$3FF0
BUFN	equ	$100
STACK	equ	$8000
NBLK	equ	15+64*X080		; the block: D0-D7, A0-A6, bits 63 to 32 of D0-D7, B0-B7, E0-E23
	org	0
	dc.l	$B800,start
V	set	0
	rept	62
	dc.l	vecs+V
V	set	V+4
	endr
start:	move.l	($F2E8).l,d0
	btst	#3,d0
	sne	d0
	cmp.b	#-X080,d0
	bne	pass
	move.l	#recs,recp
	clr.w	num
next:	move.w	#$2700,sr
	lea	($B800).l,sp
	addq.w	#1,num
	move.l	recp,a5
	move.w	(a5)+,d7		; words of the instruction
	beq	pass
	lea	dflt,a0
	lea	work,a1
	moveq	#NBLK-1,d0
.c:	move.l	(a0)+,(a1)+
	dbra	d0,.c
	lea	(CODE-$110).w,a0
	move.w	#$2C0/4-1,d0
.i:	move.l	#$4AFC4AFC,(a0)+
	dbra	d0,.i
	lea	(CODE).w,a0
	subq.w	#1,d7
.w:	move.w	(a5)+,(a0)+
	dbra	d7,.w
	lea	(BUF).w,a0
	moveq	#BUFN/4-1,d0
.m:	move.l	#$5A5AA5C3,(a0)+
	dbra	d0,.m
.p:	move.w	(a5)+,d0		; bytes of memory
	beq.s	.pe
	move.w	d0,a0
	move.w	(a5)+,d0
	move.b	d0,(a0)
	bra.s	.p
.pe:	bsr	sum
	move.l	d1,msum
	bsr	delta
	move.w	(a5)+,srin
	lea	acc,a0
	movem.l	(a5)+,d0-d3
	movem.l	d0-d3,(a0)
	move.l	a5,recp
	cpusha	bc
	ifne	X080
	move.l	d0,d4			; the accumulators: bits 39 to 8, then 7 to 0 as a product (bits 47 to 40 cannot be read)
	dc.w	$4E7B,$481C		; MOVEC D4,ACC0
	dc.w	$4E7B,$281D		; MOVEC D2,ACC1
	moveq	#2,d2
	dc.w	$4C01,$2020		; MAAC D1,D2,ACC0
	dc.w	$4C03,$2021		; MAAC D3,D2,ACC1
	lea	work,a0
	lea	work+60,a1
	lea	quad,a2
	moveq	#7,d0
.q:	move.l	(a1)+,(a2)+
	move.l	(a0)+,(a2)+
	dbra	d0,.q
	lea	quad,a0
%s	endc
	move.l	#STACK,a0
	move.l	a0,usp
	move.l	a0,sp
	movem.l	work,d0-d7/a0-a6
	clr.w	-(sp)
	move.l	#CODE,-(sp)
	move.w	srin,-(sp)
	rte

vecs:	rept	62
	bsr.w	vec
	endr
vec:	move.l	(sp)+,vnum		; (the flags are in the frame)
	movem.l	d0-d7/a0-a6,got
	ifne	X080
	lea	quad,a0
%s	lea	quad,a0
	lea	got+60,a1
	moveq	#7,d0
.q:	move.l	(a0),(a1)+
	addq.l	#8,a0
	dbra	d0,.q
	endc
	move.l	recp,a5
	move.l	vnum,d1
	sub.l	#vecs-4,d1
	lsr.l	#2,d1			; the vector
	moveq	#1,d0
	moveq	#0,d2
	move.w	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	moveq	#2,d0
	move.l	2(sp),d1
	move.l	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	moveq	#3,d0
	moveq	#0,d1
	move.w	(sp),d1
	moveq	#0,d2
	move.w	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	move.l	usp,a0
	btst	#13,d1
	beq.s	.usr
	lea	8(sp),a0
.usr:	move.l	a0,d1
	moveq	#4,d0
	move.l	(a5)+,d2		; 0: not looked at
	beq.s	.a7
	cmp.l	d1,d2
	bne	bad
.a7:	bsr	delta
	lea	work,a0
	lea	got,a1
	move.l	#$100,d0
.r:	move.l	(a0)+,d2
	move.l	(a1)+,d1
	cmp.l	d1,d2
	bne	bad
	addq.w	#1,d0
	cmp.w	#$100+NBLK,d0
	bne.s	.r
	movem.l	(a5)+,d4-d7
	ifne	X080			; less the low bits expected
	moveq	#2,d3
	moveq	#8,d0
	move.l	d4,d2
	dc.w	$4C05,$3C20		; MSAC D5,D3,ACC0
	dc.w	$4E7A,$181C		; MOVEC ACC0,D1
	cmp.l	d1,d2
	bne	bad
	moveq	#9,d0
	move.l	d6,d2
	dc.w	$4C07,$3C21		; MSAC D7,D3,ACC1
	dc.w	$4E7A,$181D		; MOVEC ACC1,D1
	cmp.l	d1,d2
	bne	bad
	endc
.x:	move.w	(a5)+,d0		; memory: address, expected, before
	beq.s	.xe
	moveq	#0,d2
	move.w	(a5)+,d2
	moveq	#0,d1
	move.w	d0,a0
	move.b	(a0),d1
	cmp.b	d1,d2
	bne	bad
	move.w	(a5)+,d1
	move.b	d1,(a0)
	bra.s	.x
.xe:	bsr	sum			; nothing else has changed
	moveq	#5,d0
	move.l	msum,d2
	cmp.l	d1,d2
	bne	bad
	move.l	a5,recp
	bra	next

sum:	lea	(BUF).w,a0
	moveq	#BUFN/4-1,d0
	moveq	#0,d1
.s:	rol.l	#1,d1
	add.l	(a0)+,d1
	dbra	d0,.s
	rts
delta:	lea	work,a1			; (offset, long word) into the block
.d:	move.w	(a5)+,d0
	bmi.s	.e
	move.l	(a5)+,(a1,d0.w)
	bra.s	.d
.e:	rts

pass:	move.w	#$600D,$F102
s:	bra.s	s
bad:	move.l	d0,$F104
	move.l	d1,$F104
	move.l	d2,$F104
	move.w	num,$F100
	move.w	#$BAD0,$F102
	bra.s	s

	cnop	0,4
vnum:	ds.l	1
recp:	ds.l	1
msum:	ds.l	1
acc:	ds.l	4
srin:	ds.w	1
num:	ds.w	1
quad:	ds.l	16
work:	ds.l	NBLK
got:	ds.l	NBLK
'''


def words(n, l):
    d = 'wl'[n > 4]
    return ''.join('\tdc.%s\t%s\n' % (d, ','.join('$%0*X' % (n, v) for v in l[i:i + 12])) for i in range(0, len(l), 12))


def regs(s):                             # sr, a7, accumulators, the block
    v = [int(x, 16) for x in s.split()]
    q = v[19:]
    lo = [x & 0xFFFFFFFF for x in q]
    hi = [x >> 32 for x in q]
    acc = []
    for a in v[17:19]:                   # bits 39 to 8; a number that is bits 7 to 0 when it is doubled and cut below 2^24
        acc += [a >> 8 & 0xFFFFFFFF, (a & 0xFF) << 23]
    return v[0], v[8], acc, lo[:8] + v[1:8] + hi[:8] + v[9:17] + [x for p in zip(hi[8:], lo[8:]) for x in p]


def mem(s):
    return dict((int(a, 16), int(b, 16)) for a, b in (x.split(':') for x in s.split()))


def main():
    out = {}
    for line in sys.stdin:
        part, name, x080, vec, pc, code, rin, rout, mi, mo = line.rstrip('\n').split('|')
        if part == 'fpu' or vec == '2' or re.match(SKIP, name):
            continue                     # (vector 2: T023)
        row = 'ammx_trap' if part == 'ammx' and vec != '-1' else part if part in ('off', 'bank', 'ammx') else next((r for r, p in ROWS if re.match(p, name)), 'have')
        out.setdefault(row, []).append((name, int(vec), int(pc, 16), [int(x, 16) for x in code.split()], regs(rin), regs(rout), mem(mi), mem(mo)))
    l = out.pop('ammx')                  # in three programs: each ends in 20,000,000 clocks with the slowest memory
    out.update({'ammx' + n: l[i::3] for i, n in enumerate(('', '2', '3'))})
    load = ''.join('\tdc.w\t$%04X,$%04X\t\t; LOAD (a0)+,%s\n' % (0xFE18 | (n >> 4) << 6, (n & 15) << 8 | 1, 'DE'[n > 7] + str(n % 8 if n < 8 else n - 8)) for n in range(8))
    load += '\tlea\twork+92,a0\n' + ''.join('\tdc.w\t$%04X\t\t; MOVEA.L (a0)+,B%d\n' % (0x1058 | n << 9, n) for n in range(8))
    load += ''.join('\tdc.w\t$%04X,$%04X\t\t; LOAD (a0)+,E%d\n' % (0xFE18 | (n >> 4) << 6, (n & 15) << 8 | 1, n - 8) for n in range(8, 32))
    store = ''.join('\tdc.w\t$%04X,$%04X\t\t; STORE D%d,(a0)+\n' % (0xFE18, n << 12 | 4, n) for n in range(8))
    store += '\tlea\tgot+92,a0\n' + ''.join('\tdc.w\t$%04X\t\t; MOVE.L B%d,(a0)+\n' % (0x10C8 | n, n) for n in range(8))
    store += ''.join('\tdc.w\t$%04X,$%04X\t\t; STORE E%d,(a0)+\n' % (0xFE18 | (n >> 4) << 7, (n & 15) << 12 | 4, n - 8) for n in range(8, 32))
    for row, tests in out.items():
        x080 = row != 'off'
        dflt = [max(set(c), key=c.count) for c in ([t[4][3][i] for t in tests] for i in range(79 if x080 else 15))]
        s = HEAD % ('AP68080, 68080 integer additions: ' + (row if x080 else 'without them (X080 = 0) a 68040'), x080, load, store)
        if row == 'ammx_trap':           # the 128-bit AMMX uses some of the free codes: t_v128_trap has them then
            s = s.replace('\tbne\tpass\n', '\tbne\tpass\n\tmove.l\t($F2E8).l,d0\n\tbtst\t#17,d0\n\tbne\tpass\n', 1)
        s += 'dflt:\n' + words(8, dflt) + '\torg\t$10000\nrecs:\n'
        for i, (name, vec, pc, code, a, b, mi, mo) in enumerate(tests):
            want = b if vec < 0 else a
            assert not any(x >= 0x3FF0 + 0x100 for x in mo if x < 0x7000), name
            s += '; %d: %s\n' % (i + 1, name) + words(4, [len(code)] + code + [x for p in mi.items() for x in p] + [0])
            s += delta(dflt, a[3]) + words(4, [a[0]]) + words(8, a[2])
            s += words(4, [4 if vec < 0 else vec]) + words(8, [pc]) + words(4, [want[0]]) + words(8, [b[1] if vec < 0 else 0])
            s += delta(a[3][:len(dflt)], want[3]) + words(8, want[2])
            s += words(4, [x for k, v in mo.items() for x in (k, v, mi.get(k, (0x5A, 0x5A, 0xA5, 0xC3)[k & 3] if k < 0x7000 else 0))] + [0])
        open(os.path.join(os.path.dirname(__file__), '../asm/t_x080_%s.s' % row), 'w').write(s + '\tdc.w\t0\n')
        print('t_x080_%s: %d tests' % (row, len(tests)))


def delta(old, new):
    return ''.join('\tdc.w\t%d\n' % (4 * i) + words(8, [new[i]]) for i in range(len(old)) if old[i] != new[i]) + '\tdc.w\t-1\n'


if __name__ == '__main__':
    main()

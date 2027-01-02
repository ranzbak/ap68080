#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""FINT and FINTRZ (doc/ISA.md section 5): operands of every class and size, the results in the four rounding modes by exact
arithmetic (fractions; round, math.trunc, floor, ceil of Python).  With an argument the same for FMOVERZ and FMOVEURZ.

usage: tb/tools/gen_fint.py > tb/asm/t_fint.s; tb/tools/gen_fint.py rz > tb/asm/t_fmoverz.s
"""
import math
import random
import sys
from fractions import Fraction

R = random.Random(36)
TOP = 1 << 63
CC = {'n': 8, 'z': 4, 'i': 2, 'nan': 1}


def value(s, e, m):
    return (-1) ** s * Fraction(m) * Fraction(2) ** (e - 16383 - 63)


def image(s, v):                                    # of an integer
    v = abs(int(v))
    if not v:
        return s, 0, 0
    n = v.bit_length()
    return s, 16383 + n - 1, v << 64 - n if n <= 64 else v >> n - 64


def fint(s, e, m, rm):
    """((s, e, m), FPSR)"""
    n = CC['n'] * s
    if e == 0x7FFF:
        if m << 1 & (1 << 64) - 1:
            return (s, e, m | 1 << 62), (n | CC['nan']) << 24 | (0 if m >> 62 & 1 else 0x4080)
        return (s, e, m), (n | CC['i']) << 24
    v = value(s, e, m)
    r = image(s, (round, math.trunc, math.floor, math.ceil)[rm](v))
    return r, (n | (0 if r[2] else CC['z'])) << 24 | (0 if value(*r) == v else 0x208)


def longs(s, e, m):
    return '$%08X,$%08X,$%08X' % (s << 31 | e << 16, m >> 32, m & 0xFFFFFFFF)


def store(s, e, m, bits, unsigned):
    """what FMOVERZ or FMOVEURZ stores, FPSR (doc/ISA.md 3.3, 8.2 point 20)"""
    lo, hi = (0, (1 << bits) - 1) if unsigned else (-1 << bits - 1, (1 << bits - 1) - 1)
    if e == 0x7FFF and m << 1 & (1 << 64) - 1:
        return (m | 1 << 62) >> 64 - bits, 0x2080 if m >> 62 & 1 else 0x4080
    if e == 0x7FFF:
        return (lo if s else hi) & hi - lo, 0x2080
    v = value(s, e, m)
    r = math.trunc(v)
    if not lo <= r <= hi:
        return (lo if s else hi) & hi - lo, 0x2080
    return r & hi - lo, 0 if r == v else 0x208


if len(sys.argv) > 1:
    ops = [(0, 0, 0), (0, 0x7FFF, 0), (0, 0x7FFF, 0xEDCBA98765432800), (0, 0x7FFF, 0xADCBA98765432800), (0, 1, TOP), (0, 0x7FFE, TOP)]
    for v in [Fraction(k, 4) for k in (1, 2, 3, 4, 5, 7, 10, 14)] + [2 ** k + d for k in (7, 8, 15, 16, 31, 32, 33, 60) for d in
              (-1, Fraction(-1, 256), 0, Fraction(3, 4), 1) if k < 40 or not d] + [R.getrandbits(40) / Fraction(256) for _ in range(20)]:
        n = v.numerator.bit_length() - v.denominator.bit_length()
        n -= v < Fraction(2) ** n
        ops.append((0, 16383 + n, int(v / Fraction(2) ** n * TOP)))
    print(r"""; SPDX-License-Identifier: GPL-2.0-or-later
; FMOVERZ and FMOVEURZ FPn,<ea> of a long, a word, a byte.  Written by tb/tools/gen_fint.py rz.
; Failure: 1 Dn, 2 FPSR, 3 memory, 4 and 5 OPERR enabled (the exception, Dn unchanged), 6 without the 68080's instructions: it is an
; FMOVE, 9 an exception; $F104 gets the operand's number, the command word, what came and what should have.
	org	0
	dc.l	$3000,start
	rept	50
	dc.l	unexp
	endr
	dc.l	h_operr
	rept	203
	dc.l	unexp
	endr
	org	$400
start:	lea	($3100).w,a1
	lea	tab,a0
	fmove.l	#$30,fpcr			; rounds up, but not here
	moveq	#6,d5
	moveq	#0,d6
	move.l	($F2E8).l,d0
	btst	#3,d0
	bne.s	.go
	fmove.s	#2.5,fp0
	dc.w	$F201,$6001
	cmp.l	#3,d1
	bne	bad
	bra	pass
.go:	moveq	#0,d7
.op:	addq.l	#1,d7
	fmovem.x (a0)+,fp0
	lea	cmds,a2
	lea	code,a3
.c:	move.w	(a2)+,d6
	beq	.nx
	jsr	(a3)
	lea	run2-run1(a3),a3
	bra	.c
.nx:	cmp.l	#tabe,a0
	bne	.op
	fmove.l	#$2030,fpcr			; OPERR enabled
	fmovem.x (tab+120).l,fp0			; infinity
	move.l	#$A5A5A5A5,d1
	moveq	#0,d4
	moveq	#4,d5
	dc.w	$F201,$6003
	cmp.w	#52,d4
	bne	bad
	moveq	#5,d5
	cmp.l	#$A5A5A5A5,d1
	bne	bad
pass:	move.w	#$600D,$F102
s:	bra.s	s
unexp:	moveq	#9,d5
bad:	move.l	d7,$F104
	move.l	d6,$F104
	move.l	d1,$F104
	move.l	(a0),$F104
	move.w	d5,$F100
	move.w	#$BAD0,$F102
	bra.s	s
h_operr: moveq	#52,d4
	fsave	-(sp)
	lea	$34(sp),sp
	rte
one	macro					; command word, size, bytes
	move.l	#$A5A5A5A5,d1
	fmove.l	#0,fpsr
	dc.w	$F201,\1
	fmove.l	fpsr,d2
	moveq	#1,d5
	cmp.l	(a0)+,d1
	bne	bad
	moveq	#2,d5
	cmp.l	(a0)+,d2
	bne	bad
	moveq	#3,d5
	move.l	d1,d3
	dc.w	$F211,\1
	move.\2	(a1),d1
	cmp.l	d1,d3
	bne	bad
	rts
	cnop	0,4
	endm
cmds:	dc.w	$6001,$6003,$7001,$7003,$7801,$7803,0
	cnop	0,4
code:
run1:	one	$6001,l
run2:	one	$6003,l
	one	$7001,w
	one	$7003,w
	one	$7801,b
	one	$7803,b
; operand; for each instruction D1 and FPSR
	org	$4000
tab:""")
    for o in [(s, e, m) for _, e, m in dict.fromkeys(ops) for s in (0, 1)]:
        print('\tdc.l\t' + longs(*o))
        r = [store(*o, b, u) for b in (32, 16, 8) for u in (0, 1)]
        print('\tdc.l\t' + ','.join('$%08X,$%X' % (0xA5A5A5A5 >> b << b | v, f) for (v, f), b in zip(r, (32, 32, 16, 16, 8, 8))))
    print('tabe:')
    sys.exit()

ops = [(s, e, m) for s in (0, 1) for e, m in ((0, 0), (0x7FFF, 0), (0x7FFF, 3 << 62), (0x7FFF, 5 << 61), (0x7FFF, TOP))]
ones = (1 << 53) - 1 << 11
for x in range(-3, 56):                             # every place of the binary point: a tie, beside a tie, an integer, all ones, random
    e = 16383 + x
    ulp1 = Fraction(2) ** (63 - x)                  # the weight of 1 in the mantissa
    for d in (0, Fraction(1, 2), 1, Fraction(3, 2)):
        m = TOP + int(ulp1 * d) if ulp1 * d < TOP else 0
        if m and not m & 0x7FF:
            ops += [(R.getrandbits(1), e, m)] + [(R.getrandbits(1), e, m + k * 0x800) for k in (-1, 1) if R.random() < .3 and TOP <= m + k * 0x800 < 1 << 64]
    ops += [(x & 1, e, ones), (~x & 1, e, R.getrandbits(52) << 11 | TOP)]
for e in (1, 16000, 16322, 16323, 16370, 16442, 16443, 16444, 17000, 0x7FFE):         # far exponents: no pipeline
    ops += [(0, e, TOP), (1, e, ones)]
ops = list(dict.fromkeys(ops))
print('; SPDX-License-Identifier: GPL-2.0-or-later')
print('; FINT and FINTRZ in hardware.  Written by tb/tools/gen_fint.py: %d operands, the results in the four rounding modes.' % len(ops))
print(r'''; Each operand in every mode, in one of the three precisions (FINT ignores them: PRM, "extended precision"), and once more with an
; exception enabled that does not come (the slow way through the FPU); from a register and as an extended number in memory.  Then
; the other formats against FMOVE and FINT, INEX2 enabled, and what traps (denormal and unnormal numbers).
; Failure: 1 value, 2 FPSR, 3 FINTRZ value, 4 its FPSR, 5 from memory, 6 format, 7 enabled INEX2, 8 denormal, 9 an exception; the
; operand's number goes to $F104, then FPCR, FPSR and the result.
; Without FINT in the core ($F2E8 bit 4 = 0): passes at once.
fi	macro				; the command word: source, destination, 1 FINT 3 FINTRZ
	dc.w	$F200,(\1)<<10|(\2)<<7|(\3)
	endm
fim	macro				; format, destination, 1 or 3: (a0)
	dc.w	$F210,$4000|(\1)<<10|(\2)<<7|(\3)
	endm
	org	0
	dc.l	$3000,start
	rept	47
	dc.l	unexp
	endr
	dc.l	h_inex
	rept	5
	dc.l	unexp
	endr
	dc.l	h_den
	rept	200
	dc.l	unexp
	endr
res	equ	$3100
	org	$400
start:	move.l	($F2E8).l,d0
	btst	#4,d0
	beq	pass
	lea	res,a1
	lea	tab,a0
	moveq	#1,d7				; the operand's number
	moveq	#0,d4
next:	move.l	d4,d6				; FPCR: precision, by turns; mode
	add.b	#$40,d4
	cmp.b	#$C0,d4
	bne.s	.m
	moveq	#0,d4
.m:	bsr	one
	bset	#15,d6				; BSUN enabled
	bsr	one
	bclr	#15,d6
	add.w	#$10,d6
	moveq	#$30,d0
	and.w	d6,d0
	bne	.m
	addq.l	#1,d7
	lea	12*5+4*4(a0),a0
	cmp.l	#tabe,a0
	bne	next
	bra	formats

one:	move.l	d6,d0
	and.w	#$30,d0
	lsr.w	#4,d0
	move.w	d0,d1
	mulu.w	#12,d1
	lea	12(a0,d1.w),a2			; the result
	lea	60(a0,d0.w*4),a3		; the FPSR
	fmove.l	#0,fpsr
	fmove.l	d6,fpcr
	fmovem.x (a0),fp0
	fi	0,1,1
	fmove.l	fpsr,d1
	moveq	#1,d5
	fmovem.x fp1,(a1)
	bsr	cmpx
	moveq	#2,d5
	cmp.l	(a3),d1
	bne	bad
	fmove.l	#0,fpsr
	fi	0,2,3
	fmove.l	fpsr,d1
	lea	12+12(a0),a2			; toward zero
	lea	64(a0),a3
	moveq	#3,d5
	fmovem.x fp2,(a1)
	bsr	cmpx
	moveq	#4,d5
	cmp.l	(a3),d1
	bne	bad
	moveq	#5,d5
	fim	2,3,3
	fmovem.x fp3,(a1)
	bsr	cmpx
	fi	0,0,3				; its own source
	fmovem.x fp0,(a1)
	bsr	cmpx
	rts
cmpx:	cmp.l	(a2)+,(a1)+
	bne	bad
	cmp.l	(a2)+,(a1)+
	bne	bad
	cmp.l	(a2)+,(a1)+
	bne	bad
	lea	-12(a1),a1
	lea	-12(a2),a2
	rts

; the other formats: as FMOVE and then FINT.  An integer is one already
fmt	macro				; format, FMOVE
	move.l	d6,d0
	and.w	#$30,d0
	fmove.l	d0,fpcr				; (FMOVE would round to the precision)
	\2	(a0),fp0
	fmove.l	d6,fpcr
	fi	0,1,1
	fi	0,2,3
	fmovem.x fp1/fp2,(res).l
	fmove.l	#0,fpsr
	fim	\1,3,1
	fmove.l	fpsr,d1
	fim	\1,4,3
	fmovem.x fp3/fp4,(res+24).l
	bsr	cmp24
	endm
fmti	macro
	fmt	\1,\2
	and.l	#$0000FF00,d1			; exact
	bne	bad
	endm
formats: moveq	#6,d5
	move.l	#$12345678,d4
	moveq	#0,d6
	lea	res+48,a0
	moveq	#0,d7
.l:	addq.l	#1,d7
	move.l	d4,d0				; exponent: single -7 to 8, double -63 to 64
	and.l	#$83FFFFFF,d0
	or.l	#$3C000000,d0
	btst	#9,d4
	beq.s	.b
	eor.l	#$7C000000,d0
.b:	move.l	d0,(a0)
	move.l	d4,4(a0)
	swap	d4
	fmt	1,fmove.s
	fmt	5,fmove.d
	fmti	0,fmove.l
	fmti	4,fmove.w
	fmti	6,fmove.b
	mulu.l	#$41C64E6D,d4
	add.l	#12345,d4
	add.w	#$10,d6
	and.w	#$F0,d6
	cmp.w	#$C0,d6
	bne.s	.n
	moveq	#0,d6
	eor.l	#$80000,d4
.n:	cmp.w	#400,d7
	bne	.l
	; Dn and #imm
	fmove.l	#$20,fpcr
	move.l	#$C0200000,d0			; -2.5
	dc.w	$F200,$4481			; FINT.S D0,FP1
	fcmp.w	#-3,fp1
	fbne	bad
	dc.w	$F23C,$4483,$C020,0		; FINTRZ.S #-2.5,FP1
	fcmp.w	#-2,fp1
	fbne	bad
	dc.w	$F200,$5881			; FINT.B D0,FP1
	fcmp.w	#0,fp1
	fbne	bad

; INEX2 enabled: FPn is not written, the exception comes with the next FPU instruction; the frame shows the operand
	moveq	#7,d5
	fmove.l	#$00000200,fpcr
	fmove.s	#2.5,fp0
	fmove.w	#9,fp1
	moveq	#0,d4
	fi	0,1,1
	fnop
	cmp.w	#49,d4
	bne	bad
	fmove.l	#0,fpcr
	fcmp.w	#9,fp1
	fbne	bad
	fmove.l	#$00000200,fpcr
	fmove.w	#3,fp0
	moveq	#0,d4
	fi	0,1,1				; exact: no exception
	fnop
	tst.w	d4
	bne	bad
	fcmp.w	#3,fp1
	fbne	bad

; denormal and unnormal: vector 55, FPn not written
	moveq	#8,d5
	fmove.l	#0,fpcr
	fmovem.x den,fp0
	fmove.w	#9,fp1
	fi	0,1,1
	cmp.w	#55,d4
	bne	bad
	moveq	#0,d4
	fmovem.x unn,fp0
	fi	0,1,3
	cmp.w	#55,d4
	bne	bad
	moveq	#0,d4
	lea	den,a0
	fim	2,1,3
	cmp.w	#55,d4
	bne	bad
	moveq	#0,d4
	lea	sden,a0
	fim	1,1,3
	cmp.w	#55,d4
	bne	bad
	fcmp.w	#9,fp1
	fbne	bad
pass:	move.w	#$600D,$F102
s:	bra.s	s
cmp24:	lea	(res).l,a2
	lea	24(a2),a3
	moveq	#5,d0
.c:	cmp.l	(a2)+,(a3)+
	bne	bad
	dbra	d0,.c
	rts
unexp:	moveq	#9,d5
bad:	move.l	d7,$F104
	move.l	d6,$F104
	move.l	d1,$F104
	move.l	(res).l,$F104
	move.l	(res+4).l,$F104
	move.l	(res+8).l,$F104
	move.w	d5,$F100
	move.w	#$BAD0,$F102
	bra.s	s
h_inex:	moveq	#49,d4
	bra.s	h
h_den:	moveq	#55,d4
h:	fsave	-(sp)
	moveq	#0,d3
	move.b	1(sp),d3
	lea	4(sp,d3.w),sp
	rte
den:	dc.l	0,$40000000,0
unn:	dc.l	$40000000,$40000000,0
sden:	dc.l	$00000001''')
print('; operand; its results to nearest, toward zero, down, up; the four FPSR')
print('\torg\t$10000\ntab:')
for o in ops:
    r = [fint(*o, rm) for rm in range(4)]
    for x in [o] + [x for x, _ in r]:
        print('\tdc.l\t' + longs(*x))
    print('\tdc.l\t' + ','.join('$%08X' % f for _, f in r))
print('tabe:')

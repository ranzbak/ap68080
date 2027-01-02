; SPDX-License-Identifier: GPL-2.0-or-later
; The frame of an FPU trap shows the operation that trapped, whatever FPU instruction stands behind it (a load, a store, FMOVEM, FSIN, FREM, ...),
; directly or with integer instructions in between, and whatever the FPU did before: every frame must be the one of the same trap with FNOP behind it.
; Failure: the cause (1 DZ, 2 SNAN, 3 OVFL, 4 UNFL, 5 INEX2, 6 FREM) * 100 + the instruction behind it (flw); $F104: the word of the frame, twice
;   * 100 + 50 no trap or a wrong kind of frame   999 an unexpected exception
FAILREG	equ	$F100
DONEREG	equ	$F102
ref	equ	$4000			; the frame with FNOP
got	equ	$4100
scrap	equ	$4200
mem	equ	$4300
first	equ	$43F0

	org	0
	dc.l	$3C00,start
	rept	9
	dc.l	bad
	endr
	dc.l	h_fl
	rept	37
	dc.l	bad
	endr
	rept	6
	dc.l	h_fp
	endr
	rept	201
	dc.l	bad
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	lea	(mem).l,a3
	lea	regs(pc),a4

c1	macro
	fdiv.x	fp1,fp0
	endm
c2	macro
	fadd.x	fp2,fp0
	endm
c3	macro
	fmul.x	fp3,fp3
	endm
c4	macro
	fmul.x	fp4,fp4
	endm
c5	macro
	fdiv.x	fp5,fp6
	endm
c6	macro
	frem.x	fp5,fp6
	endm
f0	macro
	fnop
	endm
f1	macro
	fmove.d	(dbl).l,fp7
	endm
f2	macro
	fmove.x	fp7,(a3)
	endm
f3	macro
	fmovem.x	(a4),fp0-fp7
	endm
f4	macro
	fmovem.x	fp0-fp7,(a3)
	endm
f5	macro
	fadd.x	fp5,fp7
	endm
f6	macro
	fsin.x	fp5,fp7
	endm
f7	macro
	frem.x	fp5,fp7
	endm
f8	macro
	fmove.l	#$1234,fpiar
	endm
f9	macro
	fmove.w	fp5,(a3)
	endm
i0	macro
	endm
i1	macro
	moveq	#1,d1
	endm
i2	macro
	move.l	(a3),d1
	addq.l	#1,d1
	move.l	d1,(a3)
	endm
; cause, instruction behind it, integer instructions between, buffer, FPCR
one	macro
	lea	(\4).l,a5
	move.w	#\1*100+\2,d7
	fmovem.x	(a4),fp0-fp7
	st	(first).l
	fmove.l	#\5,fpcr
	cnop	0,16
	c\1
	i\3
	f\2
	fmove.x	fp5,fp7			; two more at its heels
	fsqrt.x	fp5,fp7
	fnop
	tst.b	(first).l
	bne	none
	endm
all	macro
	one	\1,0,0,ref,\2
	move.l	(ref).l,d0
	cmp.l	#\3,d0
	bne	none
	same	\1,0,1,\2
	same	\1,1,0,\2
	same	\1,1,1,\2
	same	\1,2,0,\2
	same	\1,2,2,\2
	same	\1,3,0,\2
	same	\1,3,1,\2
	same	\1,4,0,\2
	same	\1,4,2,\2
	same	\1,5,0,\2
	same	\1,5,1,\2
	same	\1,6,0,\2
	same	\1,6,2,\2
	same	\1,7,0,\2
	same	\1,7,1,\2
	same	\1,8,0,\2
	same	\1,8,2,\2
	same	\1,9,0,\2
	same	\1,9,1,\2
	endm
same	macro
	one	\1,\2,\3,got,\4
	bsr	cmp
	endm

	moveq	#1,d6				; twice: the second time from the caches
twice:	all	1,$400,$41300000
	all	2,$4000,$41300000
	all	3,$1000,$41600000
	all	4,$800,$41600000
	all	5,$200,$41600000
	all	6,0,$41300000
	dbra	d6,twice_
	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	bra.s	*
twice_:	bra	twice

cmp:	lea	(ref).l,a0
	lea	(got).l,a1
	moveq	#12,d1
	cmp.w	#$4160,(a0)
	bne.s	.c
	moveq	#24,d1
	move.l	40(a0),40(a1)			; (FPIAR: the trapping instruction's address)
.c:	move.l	(a1)+,d0
	cmp.l	(a0)+,d0
	bne.s	.x
	dbra	d1,.c
	rts
.x:	move.l	d0,($F104).l
	move.l	-4(a0),($F104).l
	bra.s	fail

h_fl:
h_fp:	tst.b	(first).l
	beq.s	.n
	fsave	(a5)
	clr.b	(first).l
	fmove.l	#0,fpcr
	rte
.n:	fsave	(scrap).l
	rte

none:	move.w	(a5),d0
	divu	#100,d7
	mulu	#100,d7
	add.w	#50,d7
	bra.s	fail
bad:	move.w	#999,d7
fail:	moveq	#0,d1
	cpusha	dc
	movec	d1,cacr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

	cnop	0,4
dbl:	dc.l	$3FF80000,0
regs:	dc.l	$40010000,$C0000000,0		; 6
	dc.l	0,0,0				; 0
	dc.l	$7FFF0000,$80000001,$12345678	; a signalling NaN
	dc.l	$7FF00000,$9ABCDEF0,$13579000	; the square is too large
	dc.l	$00100000,$ACE13579,$BDF01800	; ... too small
	dc.l	$40000000,$C0000000,0		; 3
	dc.l	$3FFF0000,$8ABCDEF0,$01234800	; 1.08
	dc.l	$3FFF0000,$C0000000,0		; 1.5

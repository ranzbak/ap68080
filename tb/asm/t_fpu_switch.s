; SPDX-License-Identifier: GPL-2.0-or-later
; State frames: what a program wrote into a BUSY or UNIMP frame comes back from FRESTORE and FSAVE in every bit the frame has, whatever
; frame or operation was there before; and the clocks of a task switch with an IDLE and with a NULL frame (exec does it at each switch).
; Failure: the number of the case; the word found goes to $F104.
;   1 to 4 BUSY  5 to 8 UNIMP (four patterns)  10 header  20, 21 more clocks than before the frames lost their own registers (IDLE, NULL)
;   30 the clock stands still  99 an unexpected exception
FAILREG	equ	$F100
DONEREG	equ	$F102
CLOCK	equ	$F2AC
STK	equ	$B000
in	equ	$4000
out	equ	$4100
ctx	equ	$4300
LIDLE	equ	4650
LNULL	equ	3750

	org	0
	dc.l	STK,start
	rept	254
	dc.l	bad
	endr
	org	$400
start:
	move.l	#$0000C020,d0		; DTT0: $00xxxxxx copyback
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	fmove.l	#0,fpcr
	move.l	#$13579BDF,d4		; the pattern
	moveq	#1,d7
;------------------------------------------------ frames
round:	lea	busymask(pc),a3
	move.l	#$41600000,d2
	moveq	#24,d3
	bsr.s	frame
	addq.w	#4,d7
	lea	busymask+48(pc),a3	; (UNIMP is the end of BUSY, from word 13 on)
	move.l	#$41300000,d2
	moveq	#12,d3
	bsr.s	frame
	subq.w	#4,d7
	fmove.x	#1.25,fp0		; operations in between: the shadow and the result have other values
	fdiv.x	#3,fp0
	not.l	d4
	addq.w	#1,d7
	cmp.w	#3,d7
	bne.s	.n
	move.l	#$FFFFFFFF,d4
.n:	cmp.w	#5,d7
	bne.s	round
	bra.s	clocks

; fills the frame (header d2, d3 words more), FRESTORE, FSAVE, compares through the mask a3
frame:	lea	(in).l,a0
	move.l	d2,(a0)+
	lea	4(a3),a2
	move.w	d3,d1
	subq.w	#1,d1
.f:	move.l	d4,d5
	and.l	(a2)+,d5		; (the reference model keeps the undefined bits too)
	move.l	d5,(a0)+
	cmp.l	#$FFFFFFFF,d4
	beq.s	.s
	tst.l	d4
	beq.s	.s
	rol.l	#7,d4
	eor.l	#$01020408,d4
.s:	dbra	d1,.f
	frestore	(in).l
	lea	(out+104).l,a1
	fsave	-(a1)
	move.l	(a1)+,d0
	cmp.l	d2,d0
	bne.s	.h
	lea	(in+4).l,a0
	lea	4(a3),a2
	move.w	d3,d1
	subq.w	#1,d1
.c:	move.l	(a0)+,d5
	and.l	(a2)+,d5
	move.l	(a1)+,d0
	cmp.l	d5,d0
	bne	fail
	dbra	d1,.c
	rts
.h:	moveq	#10,d7
	bra	fail

;------------------------------------------------ task switches: eight, twice (the first time fills the caches)
clocks:
	clr.l	-(sp)
	frestore	(sp)+
	fmove.l	#0,fpcr
	fmove.x	#1.5,fp0
	moveq	#20,d7
	move.l	#LIDLE,d3
	bsr.s	switch
	clr.l	(null).l
	frestore	(null).l
	moveq	#21,d7
	move.l	#LNULL,d3
	bsr.s	switch
	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	bra.s	*

one	macro
	fsave	-(a2)
	tst.b	(a2)
	beq.s	.a\@
	fmovem.x	fp0-fp7,-(a2)
	fmovem.l	fpcr/fpsr/fpiar,-(a2)
	fmovem.l	(a2)+,fpcr/fpsr/fpiar
	fmovem.x	(a2)+,fp0-fp7
.a\@:	frestore	(a2)+
	endm
switch:	lea	(CLOCK).l,a5
	lea	(ctx+300).l,a2
	moveq	#1,d1
.r:	fnop
	cinvl	dc,(a5)
	move.l	(a5),d6
	rept	8
	one
	endr
	fnop
	cinvl	dc,(a5)
	move.l	(a5),d0
	dbra	d1,.r
	sub.l	d6,d0
	lea	($F104).l,a0
	move.l	d0,(a0)
	cpushl	dc,(a0)
	cmp.l	#8*4,d0
	bhs.s	.ok
	moveq	#30,d7
	bra.s	fail
.ok:	cmp.l	d3,d0
	bhi.s	fail
	rts

bad:	moveq	#99,d7
fail:	move.l	d0,($F104).l
	moveq	#0,d1
	cpusha	dc
	movec	d1,cacr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

	cnop	0,4
null:	dc.l	0
busymask:
	dc.l	-1,0,0,0,0,0,$FFFF0000,-1,-1,0,-1,0,0,$FFFF0000,0,$E3800000,$FFFF0000,$E0100000,$06100000,-1,-1,-1,-1,-1,-1

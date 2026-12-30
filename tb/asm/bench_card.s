; SPDX-License-Identifier: GPL-2.0-only
; CPU writes to memory that is not cached, as the graphics card's (T045): a measurement, with tb/h02.sh.  128 KB each, checked.
;   1  MOVE.L D0,(A1)+	2  MOVEM.L (8 registers)	3  MOVE16 out of the cache	4  STORE E0,(A1)+	5  MOVE.W D0,(A1)+
;   6  copy, MOVE.L (A0)+,(A1)+ with (A0) in the cache		7  1, with 12 clocks of other work after each long word
SIZE	equ	$20000
SRC	equ	$100000
CARD	equ	$01210000
FAILREG	equ	$0100F100
DONEREG	equ	$0100F102
STAMP	equ	$0100F108

open	macro
	lea	(SRC).l,a0
	lea	(CARD).l,a1
	nop
	move.w	#\1,(STAMP).l
	nop
	endm
clos	macro				; tag, value wanted in every long word
	nop
	move.w	#\1,(STAMP).l
	nop
	lea	(CARD).l,a1
	move.w	#SIZE/64-1,d1
	move.l	#\2,d2
.c\@:	cmp.l	(a1),d2
	bne.s	.bad\@
	cmp.l	60(a1),d2
	bne.s	.bad\@
	cmp.l	20(a1),d2
	bne.s	.bad\@
	lea	64(a1),a1
	dbra	d1,.c\@
	bra.s	.ok\@
.bad\@:	move.w	#\1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
.ok\@:
	endm

	org	0
	dc.l	$7F0000
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0000C020,d0
	movec	d0,dtt0			; 0-16 MB copyback
	move.l	#$0100C040,d0
	movec	d0,dtt1			; the same memory again, not cached: the card and the registers

	move.l	#$01010101,d0
	open	1
	move.w	#SIZE/64-1,d1
.l1:	rept	16
	move.l	d0,(a1)+
	endr
	dbra	d1,.l1
	clos	$101,$01010101

	move.l	#$02020202,d0
	move.l	d0,d2
	move.l	d0,d3
	move.l	d0,d4
	move.l	d0,d5
	move.l	d0,d6
	move.l	d0,a2
	move.l	d0,a3
	open	2
	move.w	#SIZE/64-1,d1
.l2:	movem.l	d0/d2-d6/a2-a3,(a1)
	movem.l	d0/d2-d6/a2-a3,32(a1)
	lea	64(a1),a1
	dbra	d1,.l2
	clos	$102,$02020202

	lea	(SRC).l,a0
	move.w	#1024-1,d1
.f:	move.l	#$03030303,(a0)+
	dbra	d1,.f
	open	3
	move.w	#SIZE/64-1,d1
.l3:	rept	4
	move16	(a0)+,(a1)+
	endr
	lea	-64(a0),a0
	dbra	d1,.l3
	clos	$103,$03030303

	lea	(SRC).l,a0
	move.l	#$04040404,(a0)
	move.l	#$04040404,4(a0)
	dc.w	$FE10,$0801		; load (a0),e0
	open	4
	move.w	#SIZE/64-1,d1
.l4:	rept	8
	dc.w	$FE19,$8004		; store e0,(a1)+
	endr
	dbra	d1,.l4
	clos	$104,$04040404

	move.w	#$0505,d0
	open	5
	move.w	#SIZE/64-1,d1
.l5:	rept	32
	move.w	d0,(a1)+
	endr
	dbra	d1,.l5
	clos	$105,$05050505

	lea	(SRC).l,a0
	move.w	#1024-1,d1
.g:	move.l	#$06060606,(a0)+
	dbra	d1,.g
	open	6
	move.w	#SIZE/64-1,d1
.l6:	rept	16
	move.l	(a0)+,(a1)+
	endr
	lea	-64(a0),a0
	dbra	d1,.l6
	clos	$106,$06060606

	move.l	#$07070707,d0
	open	7
	move.w	#SIZE/4-1,d1
.l7:	move.l	d0,(a1)+
	rept	12
	add.l	d3,d3			; one after the other
	endr
	dbra	d1,.l7
	clos	$107,$07070707

	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

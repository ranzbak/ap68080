; SPDX-License-Identifier: GPL-2.0-or-later
; Data cache misses: a measurement (it checks its sums).  Every loop starts with an empty data cache; stamps are the clocks of the loop.
;   tag 1 write-through, 2 copyback: * 256 +
;   1  one long word of each line, the next instruction needs it	(512 lines)
;   2  every long word, up						(512 lines)
;   3  the same with ten instructions of work a long word		(256 lines)
;   4  a long word at a time in lines in a mixed order		(512 lines)
;   5  a copy, MOVE.L (A0)+,(A1)+					(256 lines)
;   6  a line's first long word is read, the next one written	(512 lines)
;   7  code that runs once: 64 lines of ADDQ, the instruction cache empty
FAILREG	equ	$F100
DONEREG	equ	$F102
STAMP	equ	$F108
DATA	equ	$01020000		; (a mirror: the bench's registers stay out of copyback mode)

ok	macro
	beq.s	.ok\@
	move.w	#\1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
.ok\@:
	endm
open	macro
	dc.w	$F478			; cpusha dc
	lea	(DATA).l,a0
	moveq	#0,d5
	move.w	d7,(STAMP).l
	endm
clos	macro
	move.w	d7,d0
	add.w	#\1,d0
	move.w	d0,(STAMP).l
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$0100C000,d0		; dtt0: the mirror write-through
	move.w	#$100,d7
	bsr	run
	move.l	#$0100C020,d0		; copyback
	move.w	#$200,d7
	bsr	run
	move.w	#$600D,(DONEREG).l
	stop	#$2700

run:	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	(DATA).l,a0
	move.w	#512*16-1,d1
	moveq	#0,d0
.i:	move.l	d0,(a0)+
	addq.l	#1,d0
	dbra	d1,.i

	open
	move.w	#512-1,d1
.a:	move.l	(a0),d0
	add.l	d0,d5
	lea	64(a0),a0
	dbra	d1,.a
	clos	1
	cmp.l	#16*511*256,d5
	ok	1

	open
	move.w	#512*16-1,d1
.b:	add.l	(a0)+,d5
	dbra	d1,.b
	clos	2
	cmp.l	#8191*4096,d5
	ok	2

	open
	move.w	#256*16-1,d1
.c:	move.l	(a0)+,d0
	add.l	d0,d5
	move.l	d0,d2
	lsl.l	#3,d2
	eor.l	d2,d3
	add.l	d3,d4
	swap	d4
	sub.l	d2,d4
	and.l	d4,d3
	or.l	d0,d3
	dbra	d1,.c
	clos	3
	cmp.l	#4095*2048,d5
	ok	3

	open
	move.w	#512-1,d1
	moveq	#0,d3
.d:	move.w	d3,d2
	lsl.l	#6,d2
	move.l	4(a0,d2.l),d0
	add.l	d0,d5
	mulu.w	#5,d3			; all numbers below 512 once
	addq.w	#3,d3
	and.l	#511,d3
	dbra	d1,.d
	clos	4
	cmp.l	#16*511*256+512,d5
	ok	4

	open
	lea	(DATA+$20000).l,a1
	move.w	#256*16-1,d1
.e:	move.l	(a0)+,(a1)+
	dbra	d1,.e
	clos	5
	cmp.l	#4095,(DATA+$20000+4095*4).l
	ok	5

	open
	move.w	#512-1,d1
.f:	add.l	(a0),d5
	move.l	d5,4(a0)
	lea	64(a0),a0
	dbra	d1,.f
	clos	6
	cmp.l	#16*511*256,d5
	ok	6

	open
	dc.w	$F498			; cinva ic
	bra	.g
	cnop	0,64
.g:	dcb.w	64*32,$5285		; addq.l #1,d5
	clos	7
	cmp.l	#64*32,d5
	ok	7
	rts

unexp:	move.w	#$99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

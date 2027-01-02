; SPDX-License-Identifier: GPL-2.0-or-later
; T083: what write-through costs, and what copyback costs beside a unit that wants memory up to date: a measurement.
; Stamps are the clocks of a loop.  tag $1xx write-through, $2xx copyback, and with a core that has EXT_WRITER $3xx: copyback asked for, and the unit in use
;   1  fill 3 * 48 KB, MOVE.L D0,(A0)+			2  copy 48 KB, MOVE.L (A0)+,(A1)+
;   3  64 rounds over 4 KB: load, add, store back	4  a call with six registers saved and restored, 2000 times
;   5  the same with CPUSHA DC behind each call, 200 times: memory up to date before every job
;   6  CPUSHA DC with 900 dirty lines			7  ... with none
; tag $400: the push of 900 dirty lines that the unit's first register write starts; $401: the next register write
FAILREG	equ	$F100
DONEREG	equ	$F102
STAMP	equ	$F108
DATA	equ	$01020000		; (a mirror: the bench's registers stay out of copyback mode)
DST	equ	$01080000
UNIT	equ	$00DFF25E		; (memory in this bench)
open	macro
	cpusha	dc
	lea	(DATA).l,a0
	lea	(DST).l,a1
	nop
	move.w	d7,(STAMP).l
	endm
clos	macro
	nop				; the stores have left
	move.w	d7,d0
	add.w	#\1,d0
	move.w	d0,(STAMP).l
	endm
dirty	macro				; 900 lines, all blocks
	lea	(DATA).l,a0
	move.w	#900*16-1,d1
.y\@:	move.l	d1,(a0)+
	dbra	d1,.y\@
	nop
	endm

	org	0
	dc.l	$1000400,start
	rept	254
	dc.l	unexp
	endr

	org	$800
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0100C000,d0		; dtt0: the mirror write-through
	move.w	#$100,d7
	bsr	run
	move.l	#$0100C020,d0		; copyback
	move.w	#$200,d7
	bsr	run
	dirty
	move.w	d7,(STAMP).l
	move.w	d0,(UNIT).l
	nop
	move.w	#$400,(STAMP).l
	move.w	d0,(UNIT).l
	nop
	move.w	#$401,(STAMP).l
	move.l	#$0100C020,d0		; ... in name
	move.w	#$300,d7
	bsr	run
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

run:	movec	d0,dtt0
	open
	moveq	#3-1,d2			; (nothing at $xF000 to $xFFFF: the bench's registers)
.a0:	move.w	#12288-1,d1
.a:	move.l	d0,(a0)+
	dbra	d1,.a
	add.l	#$20000-$C000,a0
	dbra	d2,.a0
	clos	1

	open
	move.w	#12288-1,d1
.b:	move.l	(a0)+,(a1)+
	dbra	d1,.b
	clos	2

	open
	moveq	#64-1,d2
.c:	lea	(DATA).l,a0
	move.w	#1024-1,d1
.d:	addq.l	#1,(a0)+
	dbra	d1,.d
	dbra	d2,.c
	clos	3

	open
	move.w	#2000-1,d1
.e:	bsr.s	sub
	dbra	d1,.e
	clos	4

	open
	move.w	#200-1,d1
.f:	bsr.s	sub
	cpusha	dc
	dbra	d1,.f
	clos	5

	cpusha	dc
	dirty
	move.w	d7,(STAMP).l
	cpusha	dc
	clos	6
	cpusha	dc
	clos	7
	rts

sub:	movem.l	d2-d5/a2-a3,-(sp)
	move.l	d1,d2
	moveq	#20,d3
.l:	add.l	d2,d4
	lsl.l	#1,d2
	eor.l	d4,d5
	subq.l	#1,d3
	bne.s	.l
	movem.l	(sp)+,d2-d5/a2-a3
	rts

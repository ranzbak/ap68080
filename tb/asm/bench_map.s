; SPDX-License-Identifier: GPL-2.0-or-later
; T086: the CPU beside a unit that is at work, a measurement: DEFS="+define+EXT_WRITER=1", with and without +define+EXT_MAP=1.  Stamps are the clocks of a loop.
; tag $1xx nothing is in use, $2xx a job is running and the CPU works in fast RAM that it does not use, $3xx ... in the job's own target
;   1  fill 48 KB, MOVE.L D0,(A0)+		2  copy 24 KB, MOVE.L (A0)+,(A1)+
;   3  16 rounds over 4 KB: load, add, store back	4  a call with six registers saved and restored, 500 times
; tag $401: ten pictures: three textures and targets in turn, four jobs each with 4 KB changed twice behind each; between two pictures the unit rests until the marks have gone
DONEREG	equ	$F102
STAMP	equ	$F108
CLOCK	equ	$F2AC
POKEC	equ	$F2FC
TEX	equ	$00DFF250
DST	equ	$00DFF254
START	equ	$00DFF25E
OPTS	equ	$F2E8
open	macro
	cpusha	dc
	nop
	move.w	d7,(STAMP).l
	endm
clos	macro
	nop				; the stores have left
	move.w	d7,d0
	add.w	#\1,d0
	move.w	d0,(STAMP).l
	endm

	org	0
	dc.l	$3400,start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	(OPTS).l,d0
	lea	($11000000).l,a5	; fast RAM, copyback; $00xxxxxx is noncachable
	move.l	#$100FC020,d1
	btst	#16,d0
	bne.s	.m
	lea	($01000000).l,a5	; (without EXT_MAP this bench has no other)
	move.l	#$0100C020,d1
.m:	lea	($F000.l,a5),sp
	movec	d1,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	($50000.l,a5),a6
	move.w	#$100,d7
	bsr	run
	move.w	#$20,(POKEC).l		; the unit is at work until this goes
	lea	($10000.l,a5),a0
	move.l	a0,(TEX).l
	lea	($30000.l,a5),a0
	move.l	a0,(DST).l
	move.w	#16,(START).l
	move.w	#$200,d7
	bsr	run
	lea	($30000.l,a5),a6
	move.w	#$300,d7
	bsr	run
	move.w	#0,(POKEC).l
	bsr	rest

	move.w	#$400,d7
	open
	moveq	#10-1,d6
.p:	bsr	work
	move.w	#$20,(POKEC).l
	moveq	#3-1,d5
	move.l	a5,d4
	add.l	#$10000,d4
.t:	move.l	d4,(TEX).l
	add.l	#$20000,d4
	move.l	d4,(DST).l
	add.l	#$20000,d4
	moveq	#4-1,d3
.j:	move.w	#16,(START).l
	bsr	work
	dbra	d3,.j
	dbra	d5,.t
	move.w	#0,(POKEC).l
	bsr	rest
	dbra	d6,.p
	clos	1
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

rest:	move.l	(CLOCK).l,d0
	add.l	#6000,d0
.w:	cmp.l	(CLOCK).l,d0
	bhi.s	.w
	rts
work:	moveq	#2-1,d2
.r:	lea	($E0000.l,a5),a0
	move.w	#1024-1,d1
.d:	addq.l	#1,(a0)+
	dbra	d1,.d
	dbra	d2,.r
	rts

run:	open
	move.l	a6,a0
	move.w	#12288-1,d1
.a:	move.l	d0,(a0)+
	dbra	d1,.a
	clos	1

	open
	lea	($C0000.l,a5),a0
	move.l	a6,a1
	move.w	#6144-1,d1
.b:	move.l	(a0)+,(a1)+
	dbra	d1,.b
	clos	2

	open
	moveq	#16-1,d2
.c:	move.l	a6,a0
	move.w	#1024-1,d1
.d:	addq.l	#1,(a0)+
	dbra	d1,.d
	dbra	d2,.c
	clos	3

	open
	move.w	#500-1,d1
.e:	bsr.s	sub
	dbra	d1,.e
	clos	4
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

; SPDX-License-Identifier: GPL-2.0-or-later
; Loops with both caches off, as Kickstart's checksum of its ROM (doc/MEMORY.md section 4, "Code without the cache"): a measurement that checks its own sums.
; Stamps (log of the bench): the clocks of 512 rounds; tag = 10 * loop + the loop's place in its 16 bytes.
;   loop 1  add.l (a0)+,d5; bcc.s; addq.l; dbra	(10 bytes)
;   loop 2  the same with a call in it		(three places in memory)
;   loop 3  a poll: btst; beq.s				(8 bytes)
;   loop 4  move.l (a0)+,(a1)+; dbra			(6 bytes)
FAILREG	equ	$F100
DONEREG	equ	$F102
STAMP	equ	$F108
DATA	equ	$4000
N	equ	512

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:
	moveq	#0,d0
	movec	d0,cacr
	cinva	bc
	lea	(DATA).l,a0
	move.w	#N-1,d1
	move.l	#$90000001,d0		; carries now and then
.i:	move.l	d0,(a0)+
	add.l	#$71234567,d0
	dbra	d1,.i
	move.w	#1,(STAMP).l

sum	macro					; \1: words into the 16 bytes
	lea	(DATA).l,a0
	moveq	#0,d5
	move.w	#N-1,d1
	bra	.s\1
	cnop	0,16
	rept	\1
	nop
	endr
.s\1:
.l\1:	add.l	(a0)+,d5
	bcc.s	.n\1
	addq.l	#1,d5
.n\1:	dbra	d1,.l\1
	move.w	#10+\1,(STAMP).l
	ifeq	\1
	move.l	d5,d6
	endc
	cmp.l	d5,d6
	bne	fail
	endm
	sum	0
	sum	1
	sum	2
	sum	3
	sum	4
	sum	5
	sum	6
	sum	7

	lea	(DATA).l,a0
	moveq	#0,d5
	move.w	#N-1,d1
	bra.s	.c
	cnop	0,16
.c:	add.l	(a0)+,d5
	bsr	sub
	dbra	d1,.c
	move.w	#20,(STAMP).l
	cmp.l	d5,d6
	bne	fail

	move.w	#N-1,d1
	bra.s	.p
	cnop	0,16
.p:	btst	#0,(DATA).l
	dbne	d1,.p
	move.w	#30,(STAMP).l

	lea	(DATA).l,a0
	lea	(DATA+$1000).l,a1
	move.w	#N-1,d1
	bra.s	.m
	cnop	0,16
.m:	move.l	(a0)+,(a1)+
	dbra	d1,.m
	move.w	#40,(STAMP).l
	move.w	#$600D,(DONEREG).l
	stop	#$2700

	cnop	0,64
sub:	bcc.s	.n
	addq.l	#1,d5
.n:	rts

fail:	move.w	#1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	move.w	#$99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

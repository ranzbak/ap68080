; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a row of 16-byte stores with loads right behind: a store leaves the buffer only in a clock without a load, so a load waits while the stores under way would not find room (agen's b_hold).
; Without the wait the fifth store finds the buffer full and is issued again, 8 to 10 clocks.  Each row: 64 rounds of \1 stores, \2 clocks, \3 loads, 16 clocks; not more clocks a round than \4,
; 3 more than measured.  The last row: a store over a line's end.  Copyback, all in the cache.  Failure: the row's number, from 1; its clocks are logged.  Without the 128-bit form nothing is tested.
; Then the same rows without limits: write-through, not cached, traced, and with random interrupts (+irq=rand): the wait must end whatever holds the buffer or throws the stores away (an assertion in agen
; stops the simulator after 8 clocks), and what was loaded last must be right.
CLOCK	equ	$F2AC
LOGREG	equ	$F104
	org 0
	dc.l $0100E000,start
	org $1000
	dcb.l 9,bad
	dc.l trace
	dcb.l 15,bad
	dc.l i1,i2,i3,i4,i5,i6,i7
	dcb.l 224,bad
	org $10000
row	macro
	addq.w	#1,d7
	moveq	#1,d6			; the first time the lines and the instructions come
.p\@:	move.l	(CLOCK).l,d5
	moveq	#63,d0
	tst.w	d4
	beq.s	.m\@
	moveq	#7,d0			; (enough for the other ways)
.m\@:
	bra	.q\@
	cnop	0,16
.q\@:	lea	(a0),a1
	lea	$100+16*(\3-1)(a0),a3
	lea	$100(a0),a2
k	set	0
	rept	\1
	dc.w	$FE19,$0045|(k<<12)	; store vk,(a1)+
k	set	k+1
	endr
	rept	\2
	addq.l	#1,d2
	endr
k	set	8
	rept	\3
	dc.w	$FE1A,$0043|(k<<12)	; load (a2)+,vk
k	set	k+1
	endr
	rept	16
	addq.l	#1,d2
	endr
	subq.l	#1,d0
	bpl	.q\@
	sub.l	(CLOCK).l,d5
	neg.l	d5
	lsr.l	#6,d5
	dbra	d6,.p\@
	tst.w	d4
	bne.s	.n\@
	move.l	d5,(LOGREG).l
	cmp.w	#\4,d5
	bhi	bad
.n\@:	tst.w	d4			; the last load, v(7 + \3)
	beq.s	.o\@
	dc.w	$FE12,$0045|((7+\3)<<12)	; store vk,(a2)
	nop
	cmpm.l	(a2)+,(a3)+
	bne	bad
	cmpm.l	(a2)+,(a3)+
	bne	bad
.o\@:
	endm
start:	move.l	($F2E8).l,d0
	btst	#17,d0
	beq	pass
	lea ($0100E000).l,sp
	lea ($1000).w,a0
	movec a0,vbr
	move.l #$0200C020,d0
	movec d0,dtt0
	move.l #$0000C040,d0		; (the clock must not come from the cache)
	movec d0,dtt1
	move.l #$80008000,d0
	movec d0,cacr
	cinva bc
	lea	($02020000).l,a0
	moveq	#0,d4
	moveq	#7,d0
	lea	$100(a0),a1
.v:	move.l	d1,(a1)+		; what the loads get
	add.l	#$11223344,d1
	move.l	d1,(a1)+
	dbra	d0,.v
	bsr	rows
	moveq	#1,d4
	nop
	cpusha	dc
	move.l	#$0200C000,d0		; write-through
	movec	d0,dtt0
	bsr	rows
	nop
	cpusha	dc
	move.l	#$0200C040,d0		; not cached
	movec	d0,dtt0
	bsr	rows
	move.l	#$0200C020,d0
	movec	d0,dtt0
	tst.w	($F170).l		; random interrupts
	beq.s	.t
	move.w	#8,($F172).l
	move	#$2000,sr
	bsr	rows
	bsr	rows
	move	#$2700,sr
	move.w	#0,($F172).l
.t:	move	#$A700,sr		; traced
	bsr	rows
	move	#$2700,sr
	bra	pass
rows:	moveq	#0,d7
	row	4,0,2,30
	row	5,0,1,30
	row	5,0,4,34
	row	5,1,1,32
	row	6,0,2,34
	row	6,1,3,35
	row	8,0,4,38
	row	8,1,2,36
	addq.w	#1,d7			; 9: the first store lies over the end of a line and takes two entries; the loads of the turn before keep the buffer full.  18 clocks a turn;
	moveq	#1,d6			; without the second entry counted the store finds the buffer full in every turn and is issued again
	lea	$400(a0),a1
	lea	$4400(a0),a2
.p:	move.l	(CLOCK).l,d5
	moveq	#63,d0
	tst.w	d4
	beq.s	.m
	moveq	#7,d0
.m:	bra	.q
	cnop	0,32
.q:	dc.w	$FE29,$2045,$0078	; store v2,$78(a1)
	dc.w	$FE29,$D045,$0198
	dc.w	$FE29,$2045,$00D8
	dc.w	$FE29,$A045,$0118
	dc.w	$FE2A,$0101,$0150	; load $150(a2),e1
	move.l	$1A0(a2),d2
	dbra	d0,.q
	sub.l	(CLOCK).l,d5
	neg.l	d5
	lsr.l	#6,d5
	dbra	d6,.p
	tst.w	d4
	bne.s	.n
	move.l	d5,(LOGREG).l
	cmp.w	#21,d5
	bhi	bad
.n:	rts
trace:	addq.l	#1,d3
	rte
irq	macro
i\1:	move.w	#\1,($F172).l
	rte
	endm
	irq	1
	irq	2
	irq	3
	irq	4
	irq	5
	irq	6
	irq	7
pass:	move.w	#$600D,($F102).l
	stop	#$2700
bad:	move.w	d7,($F100).l
	move.w	#$BAD0,($F102).l
	stop	#$2700

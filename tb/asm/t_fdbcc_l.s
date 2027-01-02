; SPDX-License-Identifier: GPL-2.0-or-later
; FDBcc with an odd displacement word: the counter is all of Dn (68080, doc/ISA.md 3.3).  On a 68040 it is an address error.
; Failure: the test's number (99 an exception).
	org	0
	dc.l	$3000,start,unexp,h_ae
	rept	252
	dc.l	unexp
	endr
	org	$400
start:	fmove.w	#1,fp0
	ftst.x	fp0
	move.l	($F2E8).l,d0
	btst	#3,d0
	bne.s	x080
	moveq	#1,d7
	moveq	#0,d6
	moveq	#5,d1
	dc.w	$F249,$0000,$0009		; FDBF.L D1,*+12
	bra	bad
back:	cmp.w	#3,d6
	bne	bad
	cmp.l	#5,d1
	bne	bad
	bra	pass

x080:	moveq	#2,d7
	moveq	#0,d1
	dc.w	$F249,$0000,$0009		; 0: ends with -1
	bra.s	.a
	bra	bad
	bra	bad
.a:	cmp.l	#-1,d1
	bne	bad
	moveq	#3,d7
	move.l	#$00010000,d2
	dc.w	$F24A,$0000,$0007		; the borrow goes into the upper half: taken, 6 behind the displacement word
	bra	bad
	cmp.l	#$0000FFFF,d2
	bne	bad
	moveq	#4,d7
	move.l	#$00010000,d3
	dc.w	$F24B,$0000,$0006		; the word: ends, the upper half stays
	bra.s	.d
	bra	bad
.d:	cmp.l	#$0001FFFF,d3
	bne	bad
	moveq	#5,d7
	move.l	#$00010000,d4
	dc.w	$F24C,$000E,$0005		; FDBNE.L, true: neither
	bra.s	.b
	bra	bad
.b:	cmp.l	#$00010000,d4
	bne	bad
	moveq	#6,d7
	move.l	#$00010002,d5			; four passes, through the borrow
	moveq	#0,d1
.l:	addq.l	#1,d1
	cmp.w	#5,d1
	beq.s	.c
	dc.w	$F24D,$0001,.l-*+1		; FDBEQ.L D5,.l : not equal, goes on
	bra	bad
.c:	cmp.l	#$0000FFFE,d5
	bne	bad
	moveq	#7,d7
	moveq	#9,d6				; ends by the counter; the counter is written just before
	moveq	#0,d1
.m:	addq.l	#1,d1
	move.l	d6,d5
	subq.l	#1,d6
	dc.w	$F24D,$0000,.m-*+1
	tst.l	d5
	bpl	bad
	cmp.l	#10,d1
	bne	bad
pass:	move.w	#$600D,$F102
s:	bra.s	s
unexp:	moveq	#99,d7
bad:	move.w	d7,$F100
	move.l	d1,$F104
	move.w	#$BAD0,$F102
	bra.s	s
h_ae:	moveq	#3,d6
	move.l	#back,2(sp)
	rte

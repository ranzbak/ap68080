; SPDX-License-Identifier: GPL-2.0-only
; AP68080: a store over a line end, where there is no memory: two bus errors, some clocks apart (doc/MEMORY.md section 4).  Whatever
; else asks for the instruction boundary in between (an interrupt, a changed instruction cache), both are access errors with
; a frame of their own; the second is no double fault.  (The model alone makes one of the two, so the number is not tested.)
; Found by tools/rand/gen.py (seed 922).
;
;   1-128    an interrupt 1 to 128 clocks after the store: the access errors, one interrupt
;   201-216  CINVL 0 to 15 instructions behind the store: the access errors
;   998      an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IPLDLY	equ	$F148
NOMEM	equ	$0AC96B7E

	org	0
	dc.l	$3400,start,h_acc
	rept	23
	dc.l	unexp
	endr
	dc.l	h_irq				; 26
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	lea	(NOMEM).l,a0
	lea	(IPLDLY).l,a1
	moveq	#0,d7
.irq:	addq.l	#1,d7
	moveq	#0,d5				; access errors
	moveq	#0,d6				; interrupts
	move.w	#$2000,sr
	move.w	d7,(a1)
	clr.l	(a0)
	moveq	#63,d0
.w:	tst.l	d6
	bne.s	.w1
	dbf	d0,.w
	bra	fail				; (it did not come)
.w1:	nop
	tst.w	d5
	beq	fail
	cmp.w	#1,d6
	bne	fail
	cmp.w	#128,d7
	bne.s	.irq

	move.w	#$2700,sr
	move.w	#201,d7
	lea	(.i0+32).l,a2
.ci:	moveq	#0,d5
	clr.l	(a0)
	jmp	(a2)
.i0:	rept	16
	addq.l	#1,d4
	endr
	cinvl	ic,(a3)
	addq.l	#1,d4
	nop
	tst.w	d5
	beq	fail
	addq.w	#1,d7
	subq.l	#2,a2
	cmp.w	#217,d7
	bne.s	.ci

	move.w	#$600D,(DONEREG).l
	bra	*

h_acc:	cmp.w	#$7008,(6,sp)
	bne	unexp
	addq.l	#1,d5
	rte
h_irq:	move.w	#0,(IPLREG).l
	addq.l	#1,d6
	rte

unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	bra	*

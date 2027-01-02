; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a store of D0-D7 from 1 to 8 clocks behind the AMMX step that made the register: the lower half comes from the unit until the integer file has it
; (rtl/ap68080_ammxv.sv, r and r4).  Fillers that go alone: integer instructions that need each other, and AMMX steps.  New values in every turn, out of the cache.
; Failure number: 1 + the fillers + 16 if they are AMMX steps
W	equ	16
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
pand	macro			; PAND D1,D2,D\1
	dc.w	$FE01,$2008+(\1<<8)
	endm
one	macro			; fillers, AMMX?
	pand	0
	rept	\1
	ifeq	\2
	addq.l	#1,d6
	else
	pand	3
	endc
	endr
	dc.w	$FE11,$0004	; store d0,(a1)
	moveq	#1+\1+16*\2,d7
	bsr	check
	endm

	begin	CB
	lea	(CA+$9000).l,a1
	move.l	#$1D872B41,d1
	move.l	d1,d2
	moveq	#4-1,d5
turn:
n	set	0
	rept	8
	one	n,0
	one	n,1
n	set	n+1
	endr
	dbra	d5,turn
	bra	pass

check:	move.l	d1,d3
	and.l	d2,d3
	cmp.l	d3,d0
	bne.s	.bad
	cmp.l	4(a1),d3
	bne.s	.bad
	mulu.l	#$2C9277B5,d1
	add.l	#$AC564B05,d1
	move.l	d1,d2
	swap	d2
	rts
.bad:	bra	fail

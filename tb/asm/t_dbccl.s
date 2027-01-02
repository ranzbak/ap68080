; SPDX-License-Identifier: GPL-2.0-or-later
; 68080, DBcc with an odd displacement word: the counter is the whole register (doc/ISA.md C7; X080 = 1 only; without it: passes at once).
; Failure: 1 (the two logged registers must be FFFFFFFF and 0000FFFF)
	org	0
	dc.l	$3000,start
	rept	254
	dc.l	bad
	endr
	org	$400
start:	move.l	($F2E8).l,d0		; the core's options: bit 3 X080
	btst	#3,d0
	beq	pass
	moveq	#0,d1
	dc.w	$51C9,$0009		; DBF.L D1,*+10 : D1 = -1 as a long: not taken
	move.l	d1,$F104
	move.l	#$00010000,d2
	dc.w	$51CA,$0005		; DBF.L D2: $FFFF, taken
	nop
	nop
t:	move.l	d2,$F104
	cmp.l	#$0000FFFF,d2
	bne	bad
	cmp.l	#-1,d1
	bne	bad
pass:	move.w	#$600D,$F102
s:	bra.s	s
bad:	move.w	#1,$F100
	move.w	#$BAD0,$F102
	bra.s	s

; AP68080: MOVEC to an accumulator behind stores that still wait for the bus: it does not wait for them, and what comes
; behind it must not be ended by it (T020, T030).  Without X080 it tests nothing
	org	0
	dc.l	$3400,start
	rept	254
	dc.l	unexp
	endr
	org	$400
start:	move.w	#$600D,d6
	btst	#3,($F2EB).l		; X080
	beq.s	.x
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	($2000).l,a0
	moveq	#50,d7
	move.l	#$12345678,d1
.l:	move.l	#1000003,d2
	move.l	d1,(a0)
	move.l	d1,4(a0)
	move.l	d1,8(a0)
	move.l	d1,12(a0)
	dc.w	$4E7B,$181C		; movec d1,acc0
	divu.l	#1009,d2
	cmp.l	#991,d2
	bne.s	.f
	dc.w	$4E7A,$381C		; movec acc0,d3
	cmp.l	d1,d3
	bne.s	.f
	addq.l	#7,d1
	dbra	d7,.l
.x:	move.w	d6,($F102).l
.d:	bra.s	.d
.f:	move.w	#1,($F100).l
	move.w	#$BAD0,($F102).l
	bra.s	.d
unexp:	move.w	#99,($F100).l
	move.w	#$BAD0,($F102).l
	bra.s	unexp
